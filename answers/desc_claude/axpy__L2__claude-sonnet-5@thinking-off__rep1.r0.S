/* call-id: 213111 */
.globl axpy
.text
axpy:
    /* args: n=%rdi, a=%xmm0, x=%rsi, y=%rdx */
    testq   %rdi, %rdi
    jle     .Ldone

    /* broadcast a into ymm1 */
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm1

    movq    %rdi, %rcx
    xorq    %rax, %rax

    movq    %rcx, %r8
    andq    $-4, %r8        /* number of elements processable in groups of 4 */

.Lvec_loop:
    cmpq    %r8, %rax
    jge     .Lvec_done

    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .Lvec_loop

.Lvec_done:
    vzeroupper

.Lscalar_loop:
    cmpq    %rcx, %rax
    jge     .Ldone

    movsd   (%rsi,%rax,8), %xmm2
    movsd   (%rdx,%rax,8), %xmm3
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    ret
