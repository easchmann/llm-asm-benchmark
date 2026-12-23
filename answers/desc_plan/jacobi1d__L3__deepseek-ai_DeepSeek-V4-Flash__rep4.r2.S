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

    # If n <= 2, nothing to do (defensive)
    cmpq $3, %rsi
    jl .Ldone

    # Store base pointers
    movq %rdx, %r12          # r12 = A base
    movq %rcx, %r13          # r13 = B base

    # Compute vector count and remainder
    movq %rsi, %r14          # r14 = n
    subq $2, %r14            # r14 = n-2 (interior elements)
    movq %r14, %r15
    shrq $2, %r15            # r15 = (n-2) / 4  (number of AVX2 vectors)
    movq %r14, %rax
    andq $3, %rax            # rax = (n-2) % 4 (remainder)
    movq %rax, %rbx          # rbx = remainder (save it)

    # If vector count > 0, ensure no out-of-bounds read for last vector.
    # Last vector starts at i = (vec_count-1)*4 + 1, reads up to i+4.
    # Condition: vec_count*4 + 1 <= n-1
    movq %r15, %rax
    imulq $4, %rax           # rax = vec_count*4
    incq %rax                # rax = vec_count*4 + 1
    cmpq %rsi, %rax          # compare with n
    jle .Lok_vec             # if vec_count*4+1 <= n, safe
    decq %r15                # otherwise vec_count--
    addq $4, %rbx            # remainder += 4

.Lok_vec:
    # r15 = safe vector count, rbx = remainder

    # Preload 1/3 constant into ymm15
    vbroadcastsd const_third(%rip), %ymm15

    # Save vector count and remainder on stack for inner loops
    pushq %r15              # save vector count
    pushq %rbx              # save remainder

    # Outer loop over tsteps
    movq %rdi, %rbx          # rbx = tsteps
    testq %rbx, %rbx
    jle .Ldone_outer

.Ltstep_loop:
    # ---- Pass 1: Update B[i] from A[i-1], A[i], A[i+1] ----
    movq %r12, %r8           # r8 = A base (source)
    movq %r13, %r9           # r9 = B base (dest)
    
    # Load vector count and remainder from stack
    movq 0(%rsp), %r14       # r14 = vector count
    movq 8(%rsp), %r15       # r15 = remainder
    
    # Vector loop for pass 1
    xorq %r10, %r10          # index counter i (starts at 0, but we access i=1)
    testq %r14, %r14
    jz .Lvector_done1

.Lvector_loop1:
    # Load A[i-1 .. i+2] where i = r10+1
    leaq 1(%r10), %rax       # actual index i = r10+1
    leaq -1(%rax), %rcx      # i-1
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm0

    # Load A[i .. i+3]
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm1

    # Load A[i+1 .. i+4]
    leaq 1(%rax), %rcx
    shlq $3, %rcx
    vmovupd (%r8,%rcx), %ymm2

    # Sum and average
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    # Store to B[i .. i+3]
    movq %rax, %rcx
    shlq $3, %rcx
    vmovupd %ymm0, (%r9,%rcx)

    addq $4, %r10
    decq %r14
    jnz .Lvector_loop1

.Lvector_done1:
    # Scalar remainder for pass 1
    testq %r15, %r15
    jz .Lscalar_done1

.Lscalar_loop1:
    # i = r10 + 1 (current actual index)
    leaq 1(%r10), %rax       # i
    leaq -1(%rax), %rcx      # i-1
    shlq $3, %rcx
    movsd (%r8,%rcx), %xmm0  # A[i-1]

    movq %rax, %rcx
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + A[i]

    leaq 1(%rax), %rcx       # i+1
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + A[i+1]

    mulsd const_third(%rip), %xmm0

    movq %rax, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%r9,%rcx)

    incq %r10               # increment our chunk counter
    decq %r15
    jnz .Lscalar_loop1

.Lscalar_done1:
    # ---- Pass 2: Update A[i] from B[i-1], B[i], B[i+1] ----
    movq %r13, %r8           # r8 = B base (source)
    movq %r12, %r9           # r9 = A base (dest)
    
    # Reload vector count and remainder
    movq 0(%rsp), %r14       # vector count
    movq 8(%rsp), %r15       # remainder
    
    xorq %r10, %r10          # reset index counter

    testq %r14, %r14
    jz .Lvector_done2

.Lvector_loop2:
    leaq 1(%r10), %rax       # actual index i
    leaq -1(%rax), %rcx      # i-1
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
    vmovupd %ymm0, (%r9,%rcx)

    addq $4, %r10
    decq %r14
    jnz .Lvector_loop2

.Lvector_done2:
    # Scalar remainder for pass 2
    testq %r15, %r15
    jz .Lscalar_done2

.Lscalar_loop2:
    leaq 1(%r10), %rax       # i
    leaq -1(%rax), %rcx      # i-1
    shlq $3, %rcx
    movsd (%r8,%rcx), %xmm0  # B[i-1]

    movq %rax, %rcx
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + B[i]

    leaq 1(%rax), %rcx       # i+1
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + B[i+1]

    mulsd const_third(%rip), %xmm0

    movq %rax, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%r9,%rcx)

    incq %r10
    decq %r15
    jnz .Lscalar_loop2

.Lscalar_done2:
    # Next tstep
    decq %rbx
    jnz .Ltstep_loop

.Ldone_outer:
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
