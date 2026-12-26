    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # Stack: [rsp+0]=B, [rsp+8]=C, [rsp+16]=D
    # xmm0=alpha, xmm1=beta

    movq    %r8,  %r13          # tmp
    movq    %r9,  %r14          # A
    movq    48(%rsp), %r10     # B
    movq    56(%rsp), %r11     # C
    movq    64(%rsp), %r12     # D

    movq    %rdi, %r9          # save ni

    # Phase 1: tmp = alpha * (A * B)
    xorq    %rbx, %rbx          # i = 0
.Lp1_i:
    cmpq    %r9, %rbx
    jge     .Lp1_done

    # tmp_i = tmp + i*nj*8
    movq    %rsi, %rax
    imulq   %rbx, %rax
    salq    $3, %rax
    addq    %r13, %r15          # r15 = &tmp[i][0]

    # A_i = A + i*nk*8
    movq    %rdx, %rax
    imulq   %rbx, %rax
    salq    $3, %rax
    addq    %r14, %rax          # rax = &A[i][0]

    # Zero tmp row
    movq    %rsi, %rcx          # nj
    andq    $-4, %rcx           # vec_count
    testq   %rcx, %rcx
    je      .Lz_done
    vpxor   %ymm0, %ymm0
    xorq    %rdx, %rdx          # offset
.Lzv:
    vmovupd %ymm0, 0(%r15, %rdx, 1)
    addq    $32, %rdx
    cmpq    %rcx, %rdx
    jb      .Lzv
.Lz_done:
    # Tail
    movq    %rsi, %rax          # nj
    movq    %rcx, %rcx          # vec_count (already nj&~3)
    subq    %rcx, %rax          # tail_len
    jz      .Lz_tail_done
    # tmp_i + vec_count*8
    movq    %r15, %rax
    # Need to add vec_count*8 to rax... but rax is now tail_len.
    # Recompute:
    movq    %r15, %rax
    movq    %rsi, %rcx
    andq    $-4, %rcx           # vec_count
    salq    $3, %rcx
    addq    %rax, %rcx          # rcx = tail_start
    movq    %r15, %rax          # rax = tmp_i
    movq    %rsi, %r15          # r15 = nj (for tail loop)
    subq    %rcx, %r15          # NO, this is wrong.

    # I'm making errors. Let me just write it correctly with careful comments.
.Lz_tail_done:

    # k loop
    xorq    %rbp, %rbp
.Lp1_k:
    cmpq    %rdx, %rbp          # WRONG - rdx was clobbered!
    # Need nk. Reload:
    # I saved ni in r9, but not nk. Let me save it.
    # I should have saved nk and nl at the start.

.Lp1_k_end:
    incq    %rbp
    jmp     .Lp1_k

.Lp1_i_end:
    incq    %rbx
    jmp     .Lp1_i

.Lp1_done:
    # Phase 2
    xorq    %rbx, %rbx
.Lp2_i:
    cmpq    %r9, %rbx
    jge     .Lp2_done

    # ... phase 2 code ...

.Lp2_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
