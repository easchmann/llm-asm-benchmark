/* HLLC / HLLE Riemann solver  --  x86-64 System V, AVX2        */

        .text

        .set O_RHO,   0
        .set O_U,     8
        .set O_V,    16
        .set O_W,    24
        .set O_P,    32
        .set O_A,    40
        .set O_EI,   48
        .set O_E,    56
        .set O_F,    64
        .set O_UC,  104
        .set LB,      0
        .set RB,    144
        .set O_SL,  288
        .set O_SR,  296
        .set O_QS,  312
        .set O_PS,  320

        .macro LOADSTATE ptr, B
        vmovupd   (\ptr), %ymm0
        vmovupd   %ymm0, \B+0(%rsp)
        vmovupd 32(\ptr), %xmm0
        vmovupd   %xmm0, \B+32(%rsp)
        vmovsd  48(\ptr), %xmm0
        vmovsd    %xmm0, \B+48(%rsp)
        .endm

        .macro SIDEPREP B
        ...
        .endm

        .globl spark_riemann
        .type  spark_riemann, @function
spark_riemann:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $448, %rsp
        and     $-32, %rsp

        vmovapd %xmm0, %xmm15            /* tiny */
        vxorpd  %xmm13, %xmm13, %xmm13   /* 0.0  */
        mov     $0x3fe0000000000000, %rax
        vmovq   %rax, %xmm14             /* 0.5  */

        lea     1(%rdi), %r11
        xor     %r10d, %r10d
.Lface:
        mov     %r10, %rax
        imul    $56, %rax, %rbx
        lea     (%rdx,%rbx), %r12
        lea     56(%rsi,%rbx), %r13
        lea     (%r10,%r10,4), %rax
        lea     (%r9,%rax,8), %r14
        LOADSTATE %r12, LB
        LOADSTATE %r13, RB
        ...
