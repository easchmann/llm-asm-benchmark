# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Broadcast the scalar a to all lanes: xmm0 = {a,a}, ymm0 = {a x4}
    vmovddup    %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    # Main loop: process 16 doubles (4 x ymm) per iteration, unaligned accesses
    cmp     $16, %rdi
    jb      .Lloop8
.Lloop16:
    vmovupd      (%rsi),        %ymm1
    vmovupd    32(%rsi),        %ymm2
    vmovupd    64(%rsi),        %ymm3
    vmovupd    96(%rsi),        %ymm4
    vmulpd      %ymm0, %ymm1,  %ymm1
    vmulpd      %ymm0, %ymm2,  %ymm2
    vmulpd      %ymm0, %ymm3,  %ymm3
    vmulpd      %ymm0, %ymm4,  %ymm4
    vmovupd     %ymm1, (%rsi)
    vmovupd     %ymm2, 32(%rsi)
    vmovupd     %ymm3, 64(%rsi)
    vmovupd     %ymm4, 96(%rsi)
    add         $128, %rsi
    sub         $16,  %rdi
    cmp         $16,  %rdi
    jae         .Lloop16

.Lloop8:
    # Process 8 doubles at a time with ymm
    cmp     $8, %rdi
    jb      .Lloop4
    vmovupd      (%rsi),   %ymm1
    vmulpd       %ymm0, %ymm1, %ymm1
    vmovupd      %ymm1, (%rsi)
    add          $32, %rsi
    sub          $8,  %rdi
    jmp          .Lloop8

.Lloop4:
    # Process 4 doubles at a time with xmm
    cmp     $4, %rdi
    jb      .Lloop1
    vmovupd      (%rsi),   %xmm1
    vmulpd       %xmm0, %xmm1, %xmm1
    vmovupd      %xmm1, (%rsi)
    add          $16, %rsi
    sub          $4,  %rdi

.Lloop1:
    # Scalar tail: single doubles
    test    %rdi, %rdi
    jz      .Ldone
    vmovsd       (%rsi),   %xmm1
    vmulsd       %xmm0, %xmm1, %xmm1
    vmovsd       %xmm1, (%rsi)
    add          $8, %rsi
    sub          $1, %rdi
    jmp          .Lloop1

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
