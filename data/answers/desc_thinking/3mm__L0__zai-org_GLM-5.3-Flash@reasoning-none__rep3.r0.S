# =============================================================================
#  mm3 — chained matrix multiply
#
#      E (ni x nj) = A (ni x nk) * B (nk x nj)
#      F (nj x nl) = C (nj x nm) * D (nm x nl)
#      G (ni x nl) = E (ni x nj) * F (nj x nl)
#
#  GNU assembler, AT&T syntax, System V AMD64 ABI (Linux).
#  256-bit AVX / FMA, no AVX-512, no external calls.
#
#  Strategy: each output matrix is produced row by row.  A row is zeroed,
#  then for k = 0..inner-1 the k-th row of the right operand scaled by
#  the scalar A[i][k] / C[i][k] / E[i][k] is FMA-accumulated into it.
#  All load/store streams stay fully contiguous.
# =============================================================================

        .text
        .p2align 4
        .globl mm3
        .type mm3, @function

# rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
# stack (at entry): 8=A 16=B 24=F 32=C 40=D 48=G
mm3:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp          # entry rsp == current rsp + 136

        # ---- spill arguments into the frame -----------------------------
        #   0: ni    8: nj   16: nk   24: nl   32: nm
        #  40: E    48: A    56: B    64: F    72: C   80: D   88: G
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8,  32(%rsp)
        mov     %r9,  40(%rsp)
        mov     144(%rsp), %rax    # A
        mov     %rax, 48(%rsp)
        mov     152(%rsp), %rax    # B
        mov     %rax, 56(%rsp)
        mov     160(%rsp), %rax    # F
        mov     %rax, 64(%rsp)
        mov     168(%rsp), %rax    # C
        mov     %rax, 72(%rsp)
        mov     176(%rsp), %rax    # D
        mov     %rax, 80(%rsp)
        mov     184(%rsp), %rax    # G
        mov     %rax, 88(%rsp)

# -----------------------------------------------------------------------
# kernel 1 : E = A*B        rows: ni   inner: nk   cols: nj
#   rsi = current row of E      rdx = A element cursor
#   r14 = nj   r13 = nk   r12 = 8*nj   rdi = ni   r9 = B
# -----------------------------------------------------------------------
        mov     40(%rsp), %rsi     # E
        mov     48(%rsp), %rdx     # A
        mov     56(%rsp), %r9      # B
        mov     8(%rsp),  %r14     # nj
        mov     16(%rsp), %r13     # nk
        mov     %r14, %r12
        shl     $3, %r12           # r12 = 8*nj
.Lk1_row:
        # zero current row of E (nj doubles)
        mov     %r14, %rcx
        mov     %rsi, %rbx
        vxorps  %ymm0, %ymm0, %ymm0
.Lk1_zv:
        cmp     $4, %rcx
        jl      .Lk1_zr
        vmovupd %ymm0, (%rbx)
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk1_zv
.Lk1_zr:
        test    %rcx, %rcx
        jz      .Lk1_kinit
        vmovsd  %xmm0, (%rbx)
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk1_zr
.Lk1_kinit:
        mov     %r13, %r10         # k counter = nk
        mov     %r9, %r11          # B row 0
.Lk1_kloop:
        test    %r10, %r10
        jz      .Lk1_kdone
        vbroadcastsd (%rdx), %ymm1    # ymm1 = A[i][k]
        add     $8, %rdx
        mov     %r14, %rcx         # nj columns
        mov     %rsi, %rbx         # current E row
.Lk1_axv:
        cmp     $4, %rcx
        jl      .Lk1_axr
        vmovupd (%r11), %ymm3      # B[k][j..j+3]
        vmovupd (%rbx), %ymm2      # E[i][j..j+3]
        vfmadd231pd %ymm1, %ymm3, %ymm2
        vmovupd %ymm2, (%rbx)
        add     $32, %r11
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk1_axv
.Lk1_axr:
        test    %rcx, %rcx
        jz      .Lk1_axd
        vmovsd  (%rbx), %xmm2
        vfmadd231sd (%r11), %xmm1, %xmm2
        vmovsd  %xmm2, (%rbx)
        add     $8, %r11
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk1_axr
.Lk1_axd:
        add     %r12, %r11         # next row of B
        dec     %r10
        jmp     .Lk1_kloop
.Lk1_kdone:
        add     %r12, %rsi         # next row of E
        dec     %rdi               # rdi still holds ni
        jnz     .Lk1_row

# -----------------------------------------------------------------------
# kernel 2 : F = C*D        rows: nj   inner: nm   cols: nl
# -----------------------------------------------------------------------
        mov     64(%rsp), %rsi     # F
        mov     72(%rsp), %rdx     # C
        mov     80(%rsp), %r9      # D
        mov     24(%rsp), %r14     # nl
        mov     %r14, %r12
        shl     $3, %r12           # r12 = 8*nl
        mov     32(%rsp), %r13     # nm
        mov     8(%rsp),  %rdi     # nj
.Lk2_row:
        # zero current row of F (nl doubles)
        mov     %r14, %rcx
        mov     %rsi, %rbx
        vxorps  %ymm0, %ymm0, %ymm0
.Lk2_zv:
        cmp     $4, %rcx
        jl      .Lk2_zr
        vmovupd %ymm0, (%rbx)
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk2_zv
.Lk2_zr:
        test    %rcx, %rcx
        jz      .Lk2_kinit
        vmovsd  %xmm0, (%rbx)
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk2_zr
.Lk2_kinit:
        mov     %r13, %r10         # k counter = nm
        mov     %r9, %r11          # D row 0
.Lk2_kloop:
        test    %r10, %r10
        jz      .Lk2_kdone
        vbroadcastsd (%rdx), %ymm1    # ymm1 = C[i][k]
        add     $8, %rdx
        mov     %r14, %rcx
        mov     %rsi, %rbx
.Lk2_axv:
        cmp     $4, %rcx
        jl      .Lk2_axr
        vmovupd (%r11), %ymm3      # D[k][j..j+3]
        vmovupd (%rbx), %ymm2      # F[i][j..j+3]
        vfmadd231pd %ymm1, %ymm3, %ymm2
        vmovupd %ymm2, (%rbx)
        add     $32, %r11
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk2_axv
.Lk2_axr:
        test    %rcx, %rcx
        jz      .Lk2_axd
        vmovsd  (%rbx), %xmm2
        vfmadd231sd (%r11), %xmm1, %xmm2
        vmovsd  %xmm2, (%rbx)
        add     $8, %r11
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk2_axr
.Lk2_axd:
        add     %r12, %r11         # next row of D
        dec     %r10
        jmp     .Lk2_kloop
.Lk2_kdone:
        add     %r12, %rsi         # next row of F
        dec     %rdi
        jnz     .Lk2_row

# -----------------------------------------------------------------------
# kernel 3 : G = E*F        rows: ni   inner: nj   cols: nl
# -----------------------------------------------------------------------
        mov     88(%rsp), %rsi     # G
        mov     40(%rsp), %rdx     # E
        mov     64(%rsp), %r9      # F
        mov     24(%rsp), %r14     # nl
        mov     %r14, %r12
        shl     $3, %r12           # r12 = 8*nl
        mov     8(%rsp),  %r13     # nj
        mov     0(%rsp),  %rdi     # ni
.Lk3_row:
        # zero current row of G (nl doubles)
        mov     %r14, %rcx
        mov     %rsi, %rbx
        vxorps  %ymm0, %ymm0, %ymm0
.Lk3_zv:
        cmp     $4, %rcx
        jl      .Lk3_zr
        vmovupd %ymm0, (%rbx)
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk3_zv
.Lk3_zr:
        test    %rcx, %rcx
        jz      .Lk3_kinit
        vmovsd  %xmm0, (%rbx)
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk3_zr
.Lk3_kinit:
        mov     %r13, %r10         # k counter = nj
        mov     %r9, %r11          # F row 0
.Lk3_kloop:
        test    %r10, %r10
        jz      .Lk3_kdone
        vbroadcastsd (%rdx), %ymm1    # ymm1 = E[i][k]
        add     $8, %rdx
        mov     %r14, %rcx
        mov     %rsi, %rbx
.Lk3_axv:
        cmp     $4, %rcx
        jl      .Lk3_axr
        vmovupd (%r11), %ymm3      # F[k][j..j+3]
        vmovupd (%rbx), %ymm2      # G[i][j..j+3]
        vfmadd231pd %ymm1, %ymm3, %ymm2
        vmovupd %ymm2, (%rbx)
        add     $32, %r11
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk3_axv
.Lk3_axr:
        test    %rcx, %rcx
        jz      .Lk3_axd
        vmovsd  (%rbx), %xmm2
        vfmadd231sd (%r11), %xmm1, %xmm2
        vmovsd  %xmm2, (%rbx)
        add     $8, %r11
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk3_axr
.Lk3_axd:
        add     %r12, %r11         # next row of F
        dec     %r10
        jmp     .Lk3_kloop
.Lk3_kdone:
        add     %r12, %rsi         # next row of G
        dec     %rdi
        jnz     .Lk3_row

        vzeroupper
        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size mm3, .-mm3
        .section .note.GNU-stack, "", @progbits
