/*
 * void prefix_sum(long n, const long *a, long *out)
 *     out[i] = a[0] + a[1] + ... + a[i]         for 0 <= i < n
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 *
 * Strategy
 * --------
 * The prefix sums are computed 4 elements at a time with AVX2 (2 elements
 * per step on CPUs without AVX2).  For a block b=(a0,a1,a2,a3) and the
 * running total c of everything before the block:
 *
 *     out = (a0+c, a0+a1+c, a0+a1+a2+c, a0+a1+a2+a3+c)
 *
 * which is obtained as
 *
 *     s    = (a0, a0+a1, a2, a2+a3)          (shift/add inside 128-bit lanes)
 *     s   += (0, 0, a0+a1, a0+a1)            (lane crossing, see below)
 *     s   += (c, c, c, c)
 *
 * The chip vector is produced with vpermq (broadcast of qword 1) and a
 * saved constant mask (0,0,-1,-1).  The new running total is the broadcast
 * of the last qword, obtained with vpermq $0xFF.
 *
 * 'out' is 32-byte (16-byte in the SSE2 path) aligned by a short scalar
 * prologue (at most 3 steps); the remaining 0..3 elements are handled by a
 * scalar tail.
 */

    .text

    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 5

prefix_sum:
    /* rdi = n, rsi = a, rdx = out.
       CPUID clobbers rax, rbx, rcx, rdx: rbx is callee saved and rdx holds
       'out', so both are pushed; rdi and rsi are untouched by CPUID.      */
    pushq   %rbx
    pushq   %rdx

    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid
    andl    $0x18000000, %ecx          /* OSXSAVE (bit 27) | AVX (bit 28)  */
    cmpl    $0x18000000, %ecx
    jne     .Lno_avx2

    xorl    %ecx, %ecx
    xgetbv                             /* XCR0 -> edx:eax                   */
    andl    $6, %eax                   /* XMM (1) + YMM (2) state enabled   */
    cmpl    $6, %eax
    jne     .Lno_avx2

    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    testl   $0x20, %ebx                /* CPUID.7.0:EBX bit 5 = AVX2        */
    jne     .Lavx2

.Lno_avx2:
    popq    %rdx
    popq    %rbx
    jmp     .Lsse2

    /* ======================== AVX2 fast path ======================== */
    .p2align 5
.Lavx2:
    xorl    %r8d, %r8d                 /* running total while aligning     */
    testq   %rdi, %rdi
    jle     .Lavx2_finish

    /* scalar prologue: at most 3 elements, until 'out' is 32-byte aligned */
    movq    %rdx, %rcx
    andl    $31, %ecx
    jz      .Lavx2_aligned

    .p2align 4
.Lavx2_align:
    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, %r8
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jz      .Lavx2_finish
    movq    %rdx, %rcx
    andl    $31, %ecx
    jnz     .Lavx2_align

    .p2align 5
.Lavx2_aligned:
    vmovq   %r8, %xmm7
    vpbroadcastq %xmm7, %ymm7          /* carry = (c, c, c, c)             */
    vmovdqa .Lqmask(%rip), %ymm4       /* (0, 0, -1, -1)                   */

    cmpq    $4, %rdi
    jb      .Lavx2_tail

    .p2align 5
.Lavx2_loop:
    vmovdqu (%rsi), %ymm0              /* a0 a1 a2 a3                      */
    vpslldq $8, %ymm0, %ymm1           /*  0 a0  0 a2                      */
    vpaddq  %ymm1, %ymm0, %ymm0        /* a0 a0+a1 a2 a2+a3                */
    vpermq  $0x55, %ymm0, %ymm2        /* broadcast qword 1 (a0+a1)        */
    vpand   %ymm4, %ymm2, %ymm2        /*  0  0  a0+a1  a0+a1              */
    vpaddq  %ymm2, %ymm0, %ymm0        /* prefix of the 4-element block    */
    vpaddq  %ymm7, %ymm0, %ymm0        /* + everything before the block    */
    vmovdqu %ymm0, (%rdx)
    vpermq  $0xFF, %ymm0, %ymm7        /* new carry = last qword           */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lavx2_loop

.Lavx2_tail:
    testq   %rdi, %rdi
    jz      .Lavx2_finish
    vmovq   %xmm7, %rax                /* running total -> GPR             */
    .p2align 4
.Lavx2_tail_loop:
    movq    (%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, %rax
    movq    %rcx, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lavx2_tail_loop

.Lavx2_finish:
    vzeroupper
    ret

    /* ======================= SSE2 fallback path ======================= */
    .p2align 5
.Lsse2:
    xorl    %r8d, %r8d
    testq   %rdi, %rdi
    jle     .Lsse2_finish

    /* scalar prologue: at most 1 element, until 'out' is 16-byte aligned */
    testq   $15, %rdx
    jz      .Lsse2_aligned

    .p2align 4
.Lsse2_align:
    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, %r8
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jz      .Lsse2_finish
    testq   $15, %rdx
    jnz     .Lsse2_align

    .p2align 5
.Lsse2_aligned:
    movq    %r8, %xmm7                 /* (c, 0)                            */
    punpcklqdq %xmm7, %xmm7            /* (c, c)                            */

    cmpq    $2, %rdi
    jb      .Lsse2_tail

    .p2align 5
.Lsse2_loop:
    movdqu  (%rsi), %xmm0              /* a0 a1                            */
    pslldq  $8, %xmm0, %xmm1           /*  0 a0                            */
    paddq   %xmm1, %xmm0               /* a0 a0+a1                         */
    paddq   %xmm7, %xmm0               /* + running total                  */
    movdqu  %xmm0, (%rdx)
    pshufd  $0xEE, %xmm0, %xmm7        /* broadcast qword 1 = new total    */
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi
    cmpq    $2, %rdi
    jae     .Lsse2_loop

.Lsse2_tail:
    testq   %rdi, %rdi
    jz      .Lsse2_finish
    movq    %xmm7, %rax
    .p2align 4
.Lsse2_tail_loop:
    movq    (%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, %rax
    movq    %rcx, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lsse2_tail_loop

.Lsse2_finish:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .rodata
    .p2align 5
.Lqmask:
    .quad   0, 0, -1, -1

    .section .note.GNU-stack,"",@progbits
