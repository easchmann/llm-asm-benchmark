# mm2 — D = alpha*A*B*C + beta*D, with tmp (ni x nj) holding alpha*A*B.
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (VEX) only.

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $40, %rsp

        # save scalars / sizes
        mov     %rdi, (%rsp)            # ni
        vmovsd  %xmm0, 8(%rsp)          # alpha
        vmovsd  %xmm1, 16(%rsp)         # beta
        mov     %r8, 24(%rsp)           # tmp (base pointer)
        mov     %rsi, %rbx              # nj
        mov     %rdx, %rbp              # nk
        mov     %rcx, %r15              # nl
        mov     96(%rsp), %r12          # B
        mov     104(%rsp), %r13         # C
        mov     112(%rsp), %r14         # D
        vbroadcastsd 8(%rsp), %ymm13    # ymm13 = alpha (4 lanes)
        vmovsd  8(%rsp), %xmm5          # xmm5  = alpha (scalar)

# ------------------------------------------------------------------
# Phase 1: tmp = alpha * (A * B)
#   For each row i: zero tmp row, then for each k add
#   (alpha*A[i][k]) * B[k][:] into the tmp row.
#   rdi = rows left, r8 = current tmp row, rdx = current A row,
#   rbx = nj, rbp = nk, r12 = B
# ------------------------------------------------------------------
        mov     %r9, %rdx               # A row pointer
.Lrow1:
        test    %rdi, %rdi
        jz      .Lphase2

        # zero current tmp row (nj doubles)
        vxorps  %ymm0, %ymm0, %ymm0
        mov     %rbx, %rax
        mov     %r8, %rsi
.Lzv:
        cmp     $4, %rax
        jb      .Lzt
        vmovupd %ymm0, (%rsi)
        add     $32, %rsi
        sub     $4, %rax
        jmp     .Lzv
.Lzt:
        test    %rax, %rax
        jz      .Lzdone
        vmovsd  %xmm0, (%rsi)
        add     $8, %rsi
        dec     %rax
        jmp     .Lzt
.Lzdone:
        mov     %rbp, %rcx              # k = nk
        mov     %r12, %r11              # B row pointer
.Lk:
        vbroadcastsd (%rdx), %ymm14   # broadcast A[i][k]
        vmulpd  %ymm13, %ymm14, %ymm14   # *= alpha
        # vector body: 4 columns at a time
        mov     %rbx, %rax
        shr     $2, %rax
        mov     %r11, %rsi
        mov     %r8, %r10
.Ljv:
        test    %rax, %rax
        jz      .Ljt
        vmulpd  (%rsi), %ymm14, %ymm1
        vaddpd  (%r10), %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        add     $32, %rsi
        add     $32, %r10
        dec     %rax
        jmp     .Ljv
.Ljt:
        # scalar tail: remaining (nj & 3) columns
        mov     %rbx, %r9
        and     $3, %r9
.Ljs:
        test    %r9, %r9
        jz      .Lkn
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1     # * A[i][k]
        vmulsd  %xmm5, %xmm1, %xmm1      # * alpha
        vaddsd  (%r10), %xmm1, %xmm1
        vmovsd  %xmm1, (%r10)
        add     $8, %rsi
        add     $8, %r10
        dec     %r9
        jmp     .Ljs
.Lkn:
        add     $8, %rdx                        # next A element (row auto-advances)
        lea     (%r11,%rbx,8), %r11             # next B row
        dec     %rcx
        jnz     .Lk
        lea     (%r8,%rbx,8), %r8               # next tmp row
        dec     %rdi
        jmp     .Lrow1

# ------------------------------------------------------------------
# Phase 2: D = beta*D + tmp * C
#   For each row i, walk D row in blocks of 4 columns; for each block
#   accumulate over j: acc += tmp[i][j] * C[j][l..l+3], then combine
#   with beta*D. Tail columns handled one at a time.
#   rdi = rows left, r11 = current tmp row, rdx = current D row,
#   r9 = current C column base, rbx = nj, r15 = nl
# ------------------------------------------------------------------
.Lphase2:
        mov     24(%rsp), %r11          # tmp row pointer
        mov     %r14, %rdx              # D row pointer
        mov     %r13, %r9               # C column base pointer
        vbroadcastsd 16(%rsp), %ymm12   # ymm12 = beta (4 lanes)
        vmovsd  16(%rsp), %xmm2         # xmm2  = beta (scalar)
.Lp2row:
        test    %rdi, %rdi
        jz      .Ldone
        mov     %r15, %rcx              # columns left in this D row
.Lvblk:
        cmp     $4, %rcx
        jb      .Lstail
        vxorps  %ymm0, %ymm0, %ymm0     # accumulator (4 columns)
        mov     %rbx, %rax              # j = nj
        mov     %r9, %r10               # C[j][l..l+3] pointer
        mov     %r11, %rsi              # tmp[i][j] pointer
.Ljacc:
        vbroadcastsd (%rsi), %ymm1
        vmulpd  (%r10), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $8, %rsi
        lea     (%r10,%r15,8), %r10     # advance to C[j+1][l]
        dec     %rax
        jnz     .Ljacc
        # combine with existing D:  D = beta*D + acc
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm12, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx)
        add     $32, %rdx
        add     $32, %r9
        sub     $4, %rcx
        jmp     .Lvblk
.Lstail:
        # one tail column at a time
        test    %rcx, %rcx
        jz      .Lrowend
        vxorps  %xmm0, %xmm0, %xmm0     # scalar accumulator
        mov     %rbx, %rax
        mov     %r9, %r10
        mov     %r11, %rsi
.Lsacc:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%r10), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        add     $8, %rsi
        lea     (%r10,%r15,8), %r10
        dec     %rax
        jnz     .Lsacc
        vmovsd  (%rdx), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4     # beta * D
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx)
        add     $8, %rdx
        add     $8, %r9
        dec     %rcx
        jmp     .Lstail
.Lrowend:
        lea     (%r11,%rbx,8), %r11     # next tmp row
        # rdx already advanced by nl doubles -> next D row
        # r9  already advanced by nl doubles -> next C row
        dec     %rdi
        jmp     .Lp2row
.Ldone:
        add     $40, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2
