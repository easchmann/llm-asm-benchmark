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
    
    # Defensive check: n < 3, just return
    cmpq $3, %rsi
    jl .Ldone
    
    # Store base pointers in callee-saved registers
    movq %rdx, %r12          # r12 = A base
    movq %rcx, %r13          # r13 = B base
    
    # Compute number of interior elements (n-2)
    movq %rsi, %rax
    subq $2, %rax            # rax = n-2
    
    # We'll store:
    # r14 = vector count
    # r15 = remainder
    movq %rax, %r14          # r14 = n-2
    # Divide by 4 without using rcx (which has B pointer)
    movq %r14, %rax
    xorq %rdx, %rdx
    movq $4, %rbx
    divq %rbx                # rax = quotient, rdx = remainder
    movq %rax, %r14          # r14 = vec_count
    movq %rdx, %r15          # r15 = remainder
    
    # Check if last vector group reads out of bounds
    # Vector group starting at index i=1+4*k loads up to i+4 = 4*k+5
    # Need 4*k+5 <= n-1  =>  k <= (n-6)/4
    # Therefore safe vec_count = floor((n-6)/4) + 1 if n >= 6 else 0
    movq %r14, %rax
    imulq $4, %rax           # vec_count*4
    addq $5, %rax            # last read index + 1 (to check <= n)
    cmpq %rsi, %rax
    jle .Lvec_ok             # if last_read+1 <= n, safe
    
    # Not safe: reduce vector count by 1, add 4 to remainder
    decq %r14
    addq $4, %r15
    
.Lvec_ok:
    # Now r14 = safe vector count, r15 = remainder (0-7)
    
    # Preload 1/3 constant in ymm15
    vbroadcastsd const_third(%rip), %ymm15
    
    # Outer loop counter: rbx = tsteps
    movq %rdi, %rbx
    testq %rbx, %rbx
    jz .Lcleanup
    
.Ltstep_loop:
    # ===== Pass 1: Compute B[i] from A[i-1..i+1] =====
    # source: r12=A, dest: r13=B
    # Vector count in r14, remainder in r15
    
    # Vector loop
    xorq %r8, %r8            # r8 = loop counter for vector chunks
    testq %r14, %r14
    jz .Lskip_vec1
    
.Lvec_loop1:
    # Current element index i = 1 + r8*4
    movq %r8, %rax
    shlq $2, %rax
    addq $1, %rax            # rax = i
    
    # Load A[i-1..i+2] at offset (i-1)*8 = (i-1)*8
    leaq -1(%rax), %rcx
    shlq $3, %rcx
    vmovupd (%r12,%rcx), %ymm0
    
    # Load A[i..i+3] at offset i*8
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd (%r12,%rcx), %ymm1
    
    # Load A[i+1..i+4] at offset (i+1)*8
    leaq 1(%rax), %rcx
    shlq $3, %rcx
    vmovupd (%r12,%rcx), %ymm2
    
    # Sum and divide
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    
    # Store to B[i..i+3]
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd %ymm0, (%r13,%rcx)
    
    incq %r8
    cmpq %r14, %r8
    jl .Lvec_loop1
    
.Lskip_vec1:
    # Scalar remainder loop
    # Starting index = 1 + 4*vector_count
    movq %r14, %r8
    shlq $2, %r8
    addq $1, %r8             # r8 = starting index for scalar
    
    # Use r9 as remainder counter
    movq %r15, %r9
    testq %r9, %r9
    jz .Lskip_scalar1
    
.Lscalar_loop1:
    # i = r8
    movq %r8, %rax           # i
    
    # Load A[i-1]
    leaq -1(%rax), %rcx
    shlq $3, %rcx
    movsd (%r12,%rcx), %xmm0
    
    # + A[i]
    movq %rax, %rcx
    shlq $3, %rcx
    addsd (%r12,%rcx), %xmm0
    
    # + A[i+1]
    leaq 1(%rax), %rcx
    shlq $3, %rcx
    addsd (%r12,%rcx), %xmm0
    
    # * (1/3)
    mulsd const_third(%rip), %xmm0
    
    # Store to B[i]
    movq %rax, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%r13,%rcx)
    
    incq %r8
    decq %r9
    jnz .Lscalar_loop1
    
.Lskip_scalar1:
    
    # ===== Pass 2: Compute A[i] from B[i-1..i+1] =====
    # source: r13=B, dest: r12=A
    
    # Vector loop
    xorq %r8, %r8
    testq %r14, %r14
    jz .Lskip_vec2
    
.Lvec_loop2:
    # i = 1 + r8*4
    movq %r8, %rax
    shlq $2, %rax
    addq $1, %rax            # rax = i
    
    # Load B[i-1..i+2]
    leaq -1(%rax), %rcx
    shlq $3, %rcx
    vmovupd (%r13,%rcx), %ymm0
    
    # Load B[i..i+3]
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd (%r13,%rcx), %ymm1
    
    # Load B[i+1..i+4]
    leaq 1(%rax), %rcx
    shlq $3, %rcx
    vmovupd (%r13,%rcx), %ymm2
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    
    # Store to A[i..i+3]
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd %ymm0, (%r12,%rcx)
    
    incq %r8
    cmpq %r14, %r8
    jl .Lvec_loop2
    
.Lskip_vec2:
    # Scalar remainder
    movq %r14, %r8
    shlq $2, %r8
    addq $1, %r8             # starting index
    
    movq %r15, %r9
    testq %r9, %r9
    jz .Lskip_scalar2
    
.Lscalar_loop2:
    movq %r8, %rax           # i
    
    leaq -1(%rax), %rcx
    shlq $3, %rcx
    movsd (%r13,%rcx), %xmm0  # B[i-1]
    
    movq %rax, %rcx
    shlq $3, %rcx
    addsd (%r13,%rcx), %xmm0  # + B[i]
    
    leaq 1(%rax), %rcx
    shlq $3, %rcx
    addsd (%r13,%rcx), %xmm0  # + B[i+1]
    
    mulsd const_third(%rip), %xmm0
    
    movq %rax, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%r12,%rcx)  # A[i]
    
    incq %r8
    decq %r9
    jnz .Lscalar_loop2
    
.Lskip_scalar2:
    
    # Next time step
    decq %rbx
    jnz .Ltstep_loop
    
.Lcleanup:
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
