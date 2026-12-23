        .text
        .globl dot
        .type dot, @function
dot:
        /* rdi = n, rsi = x, rdx = y */
        xorpd   %xmm0, %xmm0          /* scalar accumulator */
        vxorpd  %ymm1, %ymm1, %ymm1   /* vector accumulator 0..3 */
        vxorpd  %ymm2, %ymm2, %ymm2   /* vector accumulator 4..7 */

        xorq    %rcx, %rcx            /* index */

        movq    %rdi, %rax
        andq    $-8, %rax             /* n rounded down to multiple of 8 */
        cmpq    $8, %rdi
        jl      .Ltail_setup

.Lmain_loop:
        cmpq    %rax, %rcx
        jge     .Lreduce

        vmovupd (%rsi,%rcx,8), %ymm3
        vmovupd 32(%rsi,%rcx,8), %ymm4
        vmovupd (%rdx,%rcx,8), %ymm5
        vmovupd 32(%rdx,%rcx,8), %ymm6

        vfmadd231pd %ymm5, %ymm3, %ymm1
        vfmadd231pd %ymm6, %ymm4, %ymm2

        addq    $8, %rcx
        jmp     .Lmain_loop

.Lreduce:
        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_setup:
.Ltail_loop:
        cmpq    %rdi, %rcx
        jge     .Ldone

        movsd   (%rsi,%rcx,8), %xmm3
        movsd   (%rdx,%rcx,8), %xmm4
        mulsd   %xmm4, %xmm3
        addsd   %xmm3, %xmm0

        incq    %rcx
        jmp     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size dot, .-dot
