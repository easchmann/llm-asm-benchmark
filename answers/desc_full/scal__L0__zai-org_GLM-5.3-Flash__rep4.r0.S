    .text
    .align 16
    .globl scal
    .type scal, @function

# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
scal:
    # Broadcast a into all lanes of ymm0 (and xmm0 low half stays a,a)
    vbroadcastsd %xmm0, %ymm0

    # Number of 4-element blocks
    movq  %rdi, %rax
    shrq  $2, %rax

    # Corresponding pointer offset for the vector loop
    # Save remainder count (n & 3)
    movq  %rdi, %r8
    andq  $3, %r8

.Lvec_loop:
    testq %rax, %rax
    je    .Lrem
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jmp     .Lvec_loop

.Lrem:
    # Handle a final pair with SSE2
    testq $2, %r8
    je    .Lscalar
    vmulpd  (%rsi), %xmm0, %xmm1
    vmovupd %xmm1, (%rsi)
    addq    $16, %rsi

.Lscalar:
    # Handle a final single element
    testq $1, %r8
    je    .Ldone
    vmulsd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
