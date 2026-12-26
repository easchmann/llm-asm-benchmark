    .text
    .globl bicg
    .type bicg, @function
bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r on stack */
    /* 6 pushes = 48 bytes, + 8 for return address = 56 -> arg7 at 56(%rsp) */
    movq    56(%rsp), %r10         /* r pointer */

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    /* zero s[0..m-1] */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
    movq    %rdi, %r11
    andq    $-4, %r11
    je      .Lzs_tail
.Lzs_loop:
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lzs_loop
.Lzs_tail:
    cmpq    %rdi, %rax
    jae     .Lzs_done
.Lzs_t1:
    vmovsd  %xmm0, (%rcx,%rax,8)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lzs_t1
.Lzs_done:

    /* r12 = row pointer into A, r13 = i, r14 = m*8 */
    movq    %rdx, %r12
    xorq    %r13, %r13
    movq    %rdi, %r14
    shlq    $3, %r14

    movq    %rdi, %r15
    andq    $-4, %r15             /* vector trip count (elements) */

.Lrow_loop:
    /* ri = r[i] broadcast */
    vbroadcastsd (%r10,%r13,8), %ymm3
    vxorpd  %ymm2, %ymm2, %ymm2   /* q accumulator */
    xorq    %rax, %rax

    testq   %r15, %r15
    je      .Lcol_tail

.Lcol_loop:
    vmovupd (%r12,%rax,8), %ymm0      /* A row chunk */
    vmovupd (%rcx,%rax,8), %ymm1      /* s chunk */
    vfmadd231pd %ymm3, %ymm0, %ymm1   /* s += r[i]*A */
    vmovupd %ymm1, (%rcx,%rax,8)
    vmovupd (%r9,%rax,8), %ymm4       /* p chunk */
    vfmadd231pd %ymm4, %ymm0, %ymm2   /* q += A*p */
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lcol_loop

.Lcol_tail:
    /* horizontal sum of ymm2 into xmm2 */
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    cmpq    %rdi, %rax
    jae     .Lstore_q
.Lcol_t1:
    vmovsd  (%r12,%rax,8), %xmm0
    vmovsd  (%rcx,%rax,8), %xmm1
    vfmadd231sd %xmm3, %xmm0, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)
    vmovsd  (%r9,%rax,8), %xmm4
    vfmadd231sd %xmm4, %xmm0, %xmm2
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lcol_t1

.Lstore_q:
    vmovsd  %xmm2, (%r8,%r13,8)

    addq    %r14, %r12
    addq    $1, %r13
    cmpq    %rsi, %r13
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
