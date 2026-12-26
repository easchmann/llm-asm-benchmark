.globl jacobi1d
.text

.section .rodata
.align 32
const_third:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333

.text
jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    # If n < 3, just return (defensive)
    cmpq $3, %rsi
    jl .Ldone
    
    # Store base pointers
    movq %rdx, %r12          # r12 = A base
    movq %rcx, %r13          # r13 = B base
    
    # Compute number of interior elements (n-2) and vector count
    movq %rsi, %rax
    subq $2, %rax            # rax = n-2 (interior elements)
    
    # Vector count = (n-2) / 4, but ensure no out-of-bounds reads
    # For each vector group starting at index i (i = 1, 5, 9, ...),
    # we read A[i-1], A[i], A[i+1] which for the last group reads A[vec_count*4+1]
    # This must be <= n-1, so we need vec_count*4+1 <= n-1
    # i.e., vec_count <= (n-2)/4
    
    movq %rax, %r14          # r14 = n-2
    movq %r14, %r15
    shrq $2, %r15            # r15 = (n-2) / 4 (initial vector count)
    
    # Check if the last vector group reads out of bounds
    # Last group reads up to A[vec_count*4 + 1]
    # If vec_count*4 + 1 > n-1, reduce by one
    movq %r15, %rbx          # save vector count in callee-saved rbx
    movq %r15, %rax
    imulq $4, %rax           # vec_count*4
    addq $1, %rax            # vec_count*4 + 1
    cmpq %rsi, %rax          # compare with n
    jle .Lok_vec
    decq %rbx                # reduce vector count
.Lok_vec:
    # rbx = safe vector count
    movq %r14, %r15          # r15 = n-2
    subq %rbx, %r15          # r15 = remainder after subtract vec_count*4
    # But remainder should only be 0-3, and vector count should be adjusted
    # Actually, let's recompute properly
    
    # Fix: safe_vec_count = min((n-2)/4, (n-2-1)/4) essentially
    # Let's just ensure last group doesn't read out of bounds
    # For vector group starting at index i, max read index is i+4
    # if i = 1 + 4*k, then max read = 5 + 4*k = (k+1)*4 + 1
    # Need (k+1)*4 + 1 <= n-1  =>  k+1 <= (n-2)/4
    # So max k = (n-2)/4 - 1, and vec_count = k+1 = (n-2)/4
    
    # Actually this is fine. Let me recompute properly.
    # n-2 interior elements. For vector group starting at index 1+4*k:
    # We load A[1+4*k-1 ... 1+4*k+3] = A[4*k ... 4*k+4]
    # So max index loaded = 4*k+4
    # Need 4*k+4 <= n-1  =>  k <= (n-5)/4
    # So vec_count should be floor((n-2)/4) but capped at floor((n-1-3)/4+1)
    
    # Simpler: vec_count = (n-2-1)/4 + 1 if safe, otherwise (n-2)/4
    # Let me just compute: vec_count = min(floor((n-2)/4), floor((n-5)/4)+1)
    # For n=5: (n-2)/4 = 0, (n-5)/4 = 0, so vec_count = 0
    # For n=6: (n-2)/4 = 1, (n-5)/4 = 0, so vec_count = 0 (but actually we can do 1)
    # Wait, let's be more careful.
    
    # For n=6, n-2=4, can we do one vector? Start at i=1, reads A[0..4], max index 4 <= 5. Yes!
    # So vec_count = 1.
    # For n=7, n-2=5, can we do one vector? Start at i=1, reads A[0..4], max index 4 <= 6. Yes!
    # vec_count = 1, remainder = 1
    # For n=8, n-2=6, can we do one vector? Start at i=1, reads A[0..4], max index 4 <= 7. Yes!
    # vec_count = 1, remainder = 2
    # For n=9, n-2=7, can we do two vectors? Start at i=1 and i=5.
    # Second vector reads A[4..8], max index 8 <= 8. Yes!
    # vec_count = 1, remainder = 3 (wait, (7/4)=1, so vec_count=1, remainder=3)
    # Actually let me just use the formula: vec_count = min((n-2)/4, (n-4)/4)
    # No, let's do it simply:
    
    # vec_count = (n-2) / 4, but if the last one would read out of bounds, reduce
    movq %r14, %r15          # r15 = n-2
    xorq %rdx, %rdx
    movq %r15, %rax
    movq $4, %rcx
    divq %rcx                # rax = quotient, rdx = remainder
    movq %rax, %rbx          # rbx = initial vec_count
    movq %rdx, %r15          # r15 = initial remainder
    
    # Check if last vector group reads out of bounds
    # Last vector group starts at i = 1 + 4*(vec_count-1)
    # Reads up to i+4 = 5 + 4*(vec_count-1) = 4*vec_count + 1
    # Need 4*vec_count + 1 <= n-1
    movq %rbx, %rax
    imulq $4, %rax           # vec_count*4
    addq $1, %rax            # vec_count*4 + 1
    cmpq %rsi, %rax          # compare with n
    jle .Lvec_ok
    decq %rbx                # reduce vec_count
    addq $4, %r15            # add 4 to remainder
.Lvec_ok:
    # rbx = safe vector count, r15 = remainder (0-3)
    
    # Store these for later use (on stack since we need rbx for outer loop)
    pushq %rbx              # vector count
    pushq %r15              # remainder
    
    # Preload 1/3 constant
    vbroadcastsd const_third(%rip), %ymm15
    
    # Outer loop over tsteps
    movq %rdi, %rbx          # rbx = tsteps (outer loop counter)
    
.Ltstep_loop:
    # ============ Pass 1: Compute B[i] = (A[i-1] + A[i] + A[i+1])/3 ============
    # Load vector count and remainder
    movq 0(%rsp), %r14       # vector count
    movq 8(%rsp), %r15       # remainder
    
    # r8 = source (A), r9 = dest (B)
    movq %r12, %r8
    movq %r13, %r9
    
    # Vector loop: process 4 elements at a time starting at index 1
    xorq %r10, %r10          # r10 = current chunk counter (0..vec_count-1)
    testq %r14, %r14
    jz .Lskip_vec1
    
.Lvec_loop1:
    # Compute element index i = 1 + r10*4
    movq %r10, %rax
    imulq $4, %rax
    addq $1, %rax            # rax = i
    
    # Load A[i-1..i+2]
    movq %rax, %rcx
    decq %rcx               # i-1
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm0
    
    # Load A[i..i+3]
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm1
    
    # Load A[i+1..i+4]
    leaq 1(%rax), %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm2
    
    # Sum and divide by 3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    
    # Store to B[i..i+3]
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd %ymm0, (%r9,%rcx)
    
    incq %r10
    cmpq %r14, %r10
    jl .Lvec_loop1
    
.Lskip_vec1:
    # Scalar remainder loop
    movq %r14, %r10
    imulq $4, %r10
    addq $1, %r10            # starting index for scalar = 1 + vec_count*4
    
    testq %r15, %r15
    jz .Lskip_scalar1
    
.Lscalar_loop1:
    movq %r10, %rax          # current index i
    decq %rax
    shlq $3, %rax
    movsd (%r8,%rax), %xmm0  # A[i-1]
    
    movq %r10, %rax
    shlq $3, %rax
    addsd (%r8,%rax), %xmm0  # + A[i]
    
    movq %r10, %rax
    incq %rax
    shlq $3, %rax
    addsd (%r8,%rax), %xmm0  # + A[i+1]
    
    mulsd const_third(%rip), %xmm0
    
    movq %r10, %rax
    shlq $3, %rax
    movsd %xmm0, (%r9,%rax)  # B[i]
    
    incq %r10
    decq %r15
    jnz .Lscalar_loop1
    
.Lskip_scalar1:
    
    # ============ Pass 2: Compute A[i] = (B[i-1] + B[i] + B[i+1])/3 ============
    # Reload vector count and remainder
    movq 0(%rsp), %r14       # vector count
    movq 8(%rsp), %r15       # remainder
    
    # r8 = source (B), r9 = dest (A)
    movq %r13, %r8
    movq %r12, %r9
    
    # Vector loop
    xorq %r10, %r10
    testq %r14, %r14
    jz .Lskip_vec2
    
.Lvec_loop2:
    movq %r10, %rax
    imulq $4, %rax
    addq $1, %rax            # i
    
    movq %rax, %rcx
    decq %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm0   # B[i-1..i+2]
    
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm1   # B[i..i+3]
    
    leaq 1(%rax), %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm2   # B[i+1..i+4]
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd %ymm0, (%r9,%rcx)   # A[i..i+3]
    
    incq %r10
    cmpq %r14, %r10
    jl .Lvec_loop2
    
.Lskip_vec2:
    # Scalar remainder loop
    movq %r14, %r10
    imulq $4, %r10
    addq $1, %r10            # starting index
    
    testq %r15, %r15
    jz .Lskip_scalar2
    
.Lscalar_loop2:
    movq %r10, %rax
    decq %rax
    shlq $3, %rax
    movsd (%r8,%rax), %xmm0  # B[i-1]
    
    movq %r10, %rax
    shlq $3, %rax
    addsd (%r8,%rax), %xmm0  # + B[i]
    
    movq %r10, %rax
    incq %rax
    shlq $3, %rax
    addsd (%r8,%rax), %xmm0  # + B[i+1]
    
    mulsd const_third(%rip), %xmm0
    
    movq %r10, %rax
    shlq $3, %rax
    movsd %xmm0, (%r9,%rax)  # A[i]
    
    incq %r10
    decq %r15
    jnz .Lscalar_loop2
    
.Lskip_scalar2:
    
    # Next time step
    decq %rbx
    jnz .Ltstep_loop
    
    # Clean up stack (remove saved counts)
    addq $16, %rsp
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
