.text

/*
 * apply_stencil(nx, ny, nz, u, v)
 * rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
 */
.align 16
apply_stencil:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r9      /* nx */
    movq    %rsi, %r10     /* ny */
    movq    %rdx, %r11     /* nz */
    movq    %rcx, %r12     /* u */
    movq    %r8,  %r13     /* v */

    movq    %r10, %r14
    imulq   %r11, %r14     /* ny*nz */

    xorq    %rbx, %rbx     /* i */
i_loop:
    cmpq    %r9, %rbx
    jge     i_done

    xorq    %r15, %r15     /* j */
j_loop:
    cmpq    %r10, %r15
    jge     j_done

    movq    %rbx, %rax
    imulq   %r10, %rax
    addq    %r15, %rax
    imulq   %r11, %rax     /* c at k=0 */

    xorq    %rbp, %rbp     /* k */
k_loop:
    cmpq    %r11, %rbp
    jge     k_done

    movsd   (%r12,%rax,8), %xmm0
    movsd   .Lsix(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    testq   %rbx, %rbx
    jz      1f
    movq    %rax, %rcx
    subq    %r14, %rcx
    movsd   (%r12,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
1:
    movq    %r9, %rcx
    decq    %rcx
    cmpq    %rcx, %rbx
    jge     2f
    movq    %rax, %rcx
    addq    %r14, %rcx
    movsd   (%r12,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
2:
    testq   %r15, %r15
    jz      3f
    movq    %rax, %rcx
    subq    %r11, %rcx
    movsd   (%r12,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
3:
    movq    %r10, %rcx
    decq    %rcx
    cmpq    %rcx, %r15
    jge     4f
    movq    %rax, %rcx
    addq    %r11, %rcx
    movsd   (%r12,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
4:
    testq   %rbp, %rbp
    jz      5f
    movq    %rax, %rcx
    decq    %rcx
    movsd   (%r12,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
5:
    movq    %r11, %rcx
    decq    %rcx
    cmpq    %rcx, %rbp
    jge     6f
    movq    %rax, %rcx
    incq    %rcx
    movsd   (%r12,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
6:
    movsd   %xmm0, (%r13,%rax,8)

    incq    %rbp
    incq    %rax
    jmp     k_loop
k_done:
    incq    %r15
    jmp     j_loop
j_done:
    incq    %rbx
    jmp     i_loop
i_done:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 8
.Lsix:
    .double 6.0
.text

/*
 * dot_product(n, a, b) -> xmm0
 * rdi=n, rsi=a, rdx=b
 */
.align 16
dot_product:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx
    movq    %rdi, %rax
    andq    $-4, %rax
dp_loop4:
    cmpq    %rax, %rcx
    jge     dp_tail
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     dp_loop4
dp_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
dp_scalar:
    cmpq    %rdi, %rcx
    jge     dp_done
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     dp_scalar
dp_done:
    vzeroupper
    ret

/*
 * cg(nx, ny, nz, iters, b, x, work) -> double in xmm0
 * SysV int args: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x
 * stack: work at [rbp+16] (after our own push %rbp; mov %rsp,%rbp)
 */
.globl cg
.type cg,@function
.align 16
cg:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $112, %rsp     /* locals; keep 16-byte alignment:
                               after push rbp(8)+5*8(40)=48, +112=160, +8(retaddr)=168
                               168 is divisible by 8 but check 16: original call made
                               rsp%16==0 before call, after call push ret addr rsp%16==8,
                               push rbp -> rsp%16==0, then 5 pushes (40) -> rsp%16==8,
                               sub 112 (112%16==0) -> rsp%16==8. Not 16-aligned!
                               Adjust sub amount to restore 16-alignment: need total pushed
                               bytes (including sub) congruent to 8 mod 16 before any call. */

    /* Fix alignment: change sub to 120 instead of 112 to make rsp%16==0 */
    add     $112, %rsp
    sub     $120, %rsp

    /* Local slots (offsets from rsp):
       0:  nx
       8:  ny
       16: nz
       24: iters
       32: b
       40: x
       48: work
       56: n
       64: r ptr
       72: p ptr
       80: q ptr
       88: rr
       96: alpha
       104: beta / rr_new
    */

    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8,  32(%rsp)
    movq    %r9,  40(%rsp)
    movq    16(%rbp), %rax   /* 7th arg: work, from caller's stack frame */
    movq    %rax, 48(%rsp)

    movq    0(%rsp), %rax
    imulq   8(%rsp), %rax
    imulq   16(%rsp), %rax
    movq    %rax, 56(%rsp)

    movq    48(%rsp), %rax
    movq    %rax, 64(%rsp)
    movq    56(%rsp), %rcx
    leaq    (%rax,%rcx,8), %rdx
    movq    %rdx, 72(%rsp)
    leaq    (%rdx,%rcx,8), %rax
    movq    %rax, 80(%rsp)

    movq    0(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    40(%rsp), %rcx
    movq    80(%rsp), %r8
    call    apply_stencil

    movq    56(%rsp), %rcx
    movq    32(%rsp), %rax
    movq    80(%rsp), %rdx
    movq    64(%rsp), %rsi
    movq    72(%rsp), %rdi
    xorq    %r8, %r8
    movq    %rcx, %r9
    andq    $-4, %r9
rinit_loop4:
    cmpq    %r9, %r8
    jge     rinit_tail
    vmovupd (%rax,%r8,8), %ymm0
    vmovupd (%rdx,%r8,8), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%r8,8)
    vmovupd %ymm0, (%rdi,%r8,8)
    addq    $4, %r8
    jmp     rinit_loop4
rinit_tail:
    cmpq    %rcx, %r8
    jge     rinit_done
    movsd   (%rax,%r8,8), %xmm0
    movsd   (%rdx,%r8,8), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi,%r8,8)
    movsd   %xmm0, (%rdi,%r8,8)
    incq    %r8
    jmp     rinit_tail
rinit_done:
    vzeroupper

    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    64(%rsp), %rdx
    call    dot_product
    movsd   %xmm0, 88(%rsp)

    xorq    %r15, %r15
it_loop:
    cmpq    24(%rsp), %r15
    jge     it_done

    movq    0(%rsp), %rdi
    movq    8(%rsp), %rsi
    movq    16(%rsp), %rdx
    movq    72(%rsp), %rcx
    movq    80(%rsp), %r8
    call    apply_stencil

    movq    56(%rsp), %rdi
    movq    72(%rsp), %rsi
    movq    80(%rsp), %rdx
    call    dot_product

    movsd   88(%rsp), %xmm1
    divsd   %xmm0, %xmm1       /* alpha = rr / pq */
    movsd   %xmm1, 96(%rsp)

    movq    56(%rsp), %rcx
    movq    40(%rsp), %rax     /* x */
    movq    72(%rsp), %rdx     /* p */
    movq    64(%rsp), %rsi     /* r */
    movq    80(%rsp), %rdi     /* q */
    vbroadcastsd 96(%rsp), %ymm3
    movsd   96(%rsp), %xmm6    /* scalar alpha */
    xorq    %r8, %r8
    movq    %rcx, %r9
    andq    $-4, %r9
upd_loop4:
    cmpq    %r9, %r8
    jge     upd_tail
    vmovupd (%rdx,%r8,8), %ymm0
    vmovupd (%rax,%r8,8), %ymm4
    vfmadd231pd %ymm3, %ymm0, %ymm4
    vmovupd %ymm4, (%rax,%r8,8)

    vmovupd (%rdi,%r8,8), %ymm1
    vmovupd (%rsi,%r8,8), %ymm5
    vmulpd  %ymm3, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%r8,8)

    addq    $4, %r8
    jmp     upd_loop4
upd_tail:
    cmpq    %rcx, %r8
    jge     upd_done
    movsd   (%rdx,%r8,8), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   (%rax,%r8,8), %xmm0
    movsd   %xmm0, (%rax,%r8,8)

    movsd   (%rdi,%r8,8), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   (%rsi,%r8,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%rsi,%r8,8)

    incq    %r8
    jmp     upd_tail
upd_done:
    vzeroupper

    movq    56(%rsp), %rdi
    movq    64(%rsp), %rsi
    movq    64(%rsp), %rdx
    call    dot_product
    movsd   %xmm0, 104(%rsp)    /* rr_new */

    movsd   104(%rsp), %xmm0
    movsd   88(%rsp), %xmm1
    divsd   %xmm1, %xmm0        /* beta = rr_new / rr */
    movsd   %xmm0, 96(%rsp)      /* reuse slot 96 for beta now */

    movq    104(%rsp), %rax
    movq    %rax, 88(%rsp)       /* rr = rr_new */

    movq    56(%rsp), %rcx
    movq    64(%rsp), %rax       /* r */
    movq    72(%rsp), %rdx       /* p */
    vbroadcastsd 96(%rsp), %ymm3
    movsd   96(%rsp), %xmm6
    xorq    %r8, %r8
    movq    %rcx, %r9
    andq    $-4, %r9
p_loop4:
    cmpq    %r9, %r8
    jge     p_tail
    vmovupd (%rdx,%r8,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd (%rax,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)
    addq    $4, %r8
    jmp     p_loop4
p_tail:
    cmpq    %rcx, %r8
    jge     p_done
    movsd   (%rdx,%r8,8), %xmm0
    mulsd   %xmm6, %xmm0
    movsd   (%rax,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%r8,8)
    incq    %r8
    jmp     p_tail
p_done:
    vzeroupper

    incq    %r15
    jmp     it_loop
it_done:
    movsd   88(%rsp), %xmm0
    add     $120, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.size cg, .-cg
