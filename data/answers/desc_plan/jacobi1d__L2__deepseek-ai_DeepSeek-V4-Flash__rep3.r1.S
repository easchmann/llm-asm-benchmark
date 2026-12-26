    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rsi, %rbp          # rbp = n
    movq %rdi, %r12          # r12 = tsteps
    movq %rdx, %r13          # r13 = A (preserve base)
    movq %rcx, %r14          # r14 = B (preserve base)
    pushq %r14

    # Defensive check: if n < 3, return
    cmpq $3, %rbp
    jl .Ldone

    # precompute m = n - 2  (number of interior points)
    leaq -2(%rbp), %rbx     # rbx = n-2

    # load constant 1/3
    movsd .Lone_third(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.Louter:
    movq %r13, %rdx          # rdx = A
    movq %r14, %rcx          # rcx = B

    # -------- Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 --------
    movq $1, %r9             # i = 1
    movq %rbx, %r10          # remaining = m
    
    # Handle vector part (process groups of 4 starting at i=1)
    cmpq $4, %r10
    jl .Lb_remainder_init

.Lb_vec_loop:
    # For vector processing, we need to handle the offset correctly.
    # Starting at i = r9, load A[i-1], A[i], A[i+1] for 4 elements.
    # A[i-1] at offset -8 from current A[pos], but we adjust pointer.
    
    # Move pointer to A + (r9-1)*8 to align loads properly
    leaq -8(%rdx), %r11     # pointer to A[r9-1]
    
    vmovupd (%r11), %ymm0      # A[i-1..i+2]
    vmovupd 8(%r11), %ymm1     # A[i..i+3]
    vmovupd 16(%r11), %ymm2    # A[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)      # store to B[i..i+3]
    
    # Advance pointers by 4 elements
    addq $32, %rdx
    addq $32, %rcx
    addq $4, %r9
    subq $4, %r10
    cmpq $4, %r10
    jge .Lb_vec_loop

.Lb_remainder_init:
    testq %r10, %r10
    jz .Lb_done

.Lb_scalar_loop:
    movsd -8(%rdx), %xmm0        # A[i-1]
    addsd (%rdx), %xmm0          # + A[i]
    addsd 8(%rdx), %xmm0         # + A[i+1]
    mulsd %xmm15, %xmm0          # * (1/3)
    movsd %xmm0, (%rcx)          # B[i]
    addq $8, %rdx
    addq $8, %rcx
    incq %r9
    decq %r10
    jnz .Lb_scalar_loop

.Lb_done:

    # -------- Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 --------
    movq %r13, %rdx          # rdx = A
    movq %r14, %rcx          # rcx = B

    movq $1, %r9             # i = 1
    movq %rbx, %r10          # remaining = m
    
    cmpq $4, %r10
    jl .La_remainder_init

.La_vec_loop:
    # Same pattern for step 2, but reading from B, writing to A
    leaq -8(%rcx), %r11     # pointer to B[i-1]
    
    vmovupd (%r11), %ymm0      # B[i-1..i+2]
    vmovupd 8(%r11), %ymm1     # B[i..i+3]
    vmovupd 16(%r11), %ymm2    # B[i+1..i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)      # store to A[i..i+3]
    
    addq $32, %rdx
    addq $32, %rcx
    addq $4, %r9
    subq $4, %r10
    cmpq $4, %r10
    jge .La_vec_loop

.La_remainder_init:
    testq %r10, %r10
    jz .La_done

.La_scalar_loop:
    movsd -8(%rcx), %xmm0        # B[i-1]
    addsd (%rcx), %xmm0          # + B[i]
    addsd 8(%rcx), %xmm0         # + B[i+1]
    mulsd %xmm15, %xmm0          # * (1/3)
    movsd %xmm0, (%rdx)          # A[i]
    addq $8, %rdx
    addq $8, %rcx
    incq %r9
    decq %r10
    jnz .La_scalar_loop

.La_done:

    decq %r12
    jnz .Louter

.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.Lone_third:
    .double 0.33333333333333333333
