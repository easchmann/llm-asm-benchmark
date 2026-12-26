        .text
        .globl  scal
        .type   scal, @function
scal:
        # System V ABI: rdi = n, xmm0 = a, rsi = x
        # Broadcast a into all four 64-bit lanes of ymm0.
        vbroadcastsd %xmm0, %ymm0

        movq    %rdi, %rax
        andq    $-4, %rax               # rax = length of 4-wide vector part
        xorl    %ecx, %ecx              # i = 0

        # --- vector part: i < rax, step 4 ---
        cmpq    %rax, %rcx
        jae     .Lscalar
.Lloop4:
        vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1
        vmovupd %ymm1, (%rsi,%rcx,8)
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lloop4

        # --- scalar tail: i < n, step 1 ---
.Lscalar:
        cmpq    %rdi, %rcx
        jae     .Ldone
.Lloop1:
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi,%rcx,8)
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jb      .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
