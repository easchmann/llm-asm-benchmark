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
    
    # Compute vector count and remainder
    # vec_count = (n-2) / 4, remainder = (n-2) % 4
    movq %rax, %r14          # r14 = n-2
    xorq %rdx, %rdx
    movq %r14, %rax
    movq $4, %rcx
    divq %rcx                # rax = quotient, rdx = remainder
    movq %rax, %rbx          # rbx = initial vec_count
    movq %rdx, %r15          # r15 = initial remainder
    
    # Check if the last vector group reads out of bounds
    # For vector group starting at index i = 1+4*k, reads up to i+4 = 4*k+5
    # Need 4*k+5 <= n-1, so highest safe k is when k+1 <= (n-2)/4
    # Last group reads up to 4*vec_count+1 (since i=1+4*(vec_count-1), reads to 1+4*vec_count+3 = 4*vec_count+4? Let's verify:
    # Load at indices [i-1, i] vector of 4, and [i+1] vector of 4
    # For i = 1+4*k: loads at i-1=4*k, i=4*k+1, i+1=4*k+2, covering up to 4*k+5
    # Need 4*k+5 <= n-1 => k <= (n-6)/4
    # So safe vec_count = k+1 = floor((n-5)/4)
    
    # Simpler: compute safe_vec_count = min((n-2)/4, (n-5+4)/4) = min((n-2)/4, (n-1)/4)
    # Actually, just try and reduce if out of bounds:
    movq %rbx, %rax
    imulq $4, %rax           # vec_count*4
    addq $5, %rax            # vec_count*4+5 = last read index for last group
    cmpq %rsi, %rax          # if <= n, then safe
    jle .Lvec_ok
    decq %rbx                # reduce vec_count
    addq $4, %r15            # add 4 to remainder
.Lvec_ok:
    # rbx = safe vector count, r15 = remainder (0-7, but after reduce it's 0-7; let's fix)
    # After the reduction, remainder could be up to 7, but we'll handle up to 7 scalar
    # Actually, we only reduced by max 1, so remainder is 0-7, but scalar loop handles any count.
    # Let's store these for later use
    pushq %rbx              # stack offset 8 = vector count
    pushq %r15              # stack offset 0 = remainder
    
    # Preload 1/3 constant
    vbroadcastsd const_third(%rip), %ymm15
    
    # Outer loop over tsteps
    movq %rdi, %rbx          # rbx = tsteps (outer loop counter)
    testq %rbx, %rbx
    jz .Lcleanup
    
.Ltstep_loop:
    # ============ Pass 1: Compute B[i] = (A[i-1] + A[i] + A[i+1])/3 ============
    # Load vector count and remainder
    movq 0(%rsp), %r14       # r14 = vector count
    movq 8(%rsp), %r15       # r15 = remainder
    
    # r8 = source (A), r9 = dest (B)
    movq %r12, %r8
    movq %r13, %r9
    
    # Vector loop: process 4 elements at a time starting at index 1
    xorq %r10, %r10          # r10 = current chunk counter (0..vec_count-1)
    testq %r14, %r14
    jz .Lskip_vec1
    
.Lvec_loop1:
    # Element index i = 1 + r10*4
    movq %r10, %rax
    shlq $2, %rax           # multiply by 4
    addq $1, %rax           # rax = i
    
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    leaq -1(%rax), %rcx     # i-1
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm0
    
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm1
    
    leaq 1(%rax), %rcx      # i+1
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
    shlq $2, %r10
    addq $1, %r10           # starting index for scalar = 1 + 4*vec_count
    
    testq %r15, %r15
    jz .Lskip_scalar1
    
.Lscalar_loop1:
    movq %r10, %rax         # current index i
    leaq -1(%rax), %rcx     # i-1
    shlq $3, %rcx
    movsd (%r8,%rcx), %xmm0  # A[i-1]
    
    movq %rax, %rcx
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + A[i]
    
    leaq 1(%rax), %rcx      # i+1
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + A[i+1]
    
    mulsd const_third(%rip), %xmm0
    
    movq %rax, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%r9,%rcx)  # B[i]
    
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
    shlq $2, %rax
    addq $1, %rax           # i
    
    leaq -1(%rax), %rcx     # i-1
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm0   # B[i-1..i+2]
    
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm1   # B[i..i+3]
    
    leaq 1(%rax), %rcx      # i+1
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
    shlq $2, %r10
    addq $1, %r10           # starting index
    
    testq %r15, %r15
    jz .Lskip_scalar2
    
.Lscalar_loop2:
    movq %r10, %rax         # current index i
    leaq -1(%rax), %rcx     # i-1
    shlq $3, %rcx
    movsd (%r8,%rcx), %xmm0  # B[i-1]
    
    movq %rax, %rcx
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + B[i]
    
    leaq 1(%rax), %rcx      # i+1
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + B[i+1]
    
    mulsd const_third(%rip), %xmm0
    
    movq %rax, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%r9,%rcx)  # A[i]
    
    incq %r10
    decq %r15
    jnz .Lscalar_loop2
    
.Lskip_scalar2:
    
    # Next time step
    decq %rbx
    jnz .Ltstep_loop
    
.Lcleanup:
    # Remove saved counts from stack
    addq $16, %rsp
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
