# =============================================================================
#  mm3 — chained matrix multiply
#
#      E (ni x nj) = A (ni x nk) * B (nk x nj)
#      F (nj x nl) = C (nj x nm) * D (nm x nl)
#      G (ni x nl) = E (ni x nj) * F (nj x nl)
#
#  GNU assembler, AT&T syntax, x86-64 System V ABI (Linux).
#  256-bit AVX2 + FMA.  No AVX-512, no external calls.
#
#  Row-at-a-time outer product: zero the destination row once, then for
#  k = 0..inner-1 FMA the k-th row of the right factor — scaled by the
#  broadcast scalar left[i][k] — into it.  The row pointer of the right
#  factor (r11) is reset to the matrix base for every output row and is
#  advanced by one row stride exactly once per k step; a separate
#  column cursor (rax) walks the row itself.  The scalar stream of the
#  left matrix (rdx) walks its rows naturally since exactly one row is
#  consumed per output row.
# =============================================================================

        .text
        .p2align 4
        .globl mm3
        .type   mm3, @function

#  integer args: ni=rdi  nj=rsi  nk=rdx  nl=rcx  nm=r8   E=r9
#  stack args at entry (entry_rsp + off): A=8 B=16 F=24 C=32 D=40 G=48
mm3:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp          # entry rsp == rsp (now) + 136

        # ---- spill parameters ----------------------------------------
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
#  kernel 1 :  E = A * B        rows = ni   inner = nk   cols = nj
#    rsi = E row base      rdx = A element cursor (walks all of A)
#    r9  = B base          r11 = B row pointer    rax = B column cursor
#    r14 = nj   r13 = nk   r12 = 8*nj   rdi = row counter (ni)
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
        jl      .Lk1_zs
        vmovupd %ymm0, (%rbx)
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk1_zv
.Lk1_zs:
        test    %rcx, %rcx
        jz      .Lk1_kinit
        vmovsd  %xmm0, (%rbx)
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk1_zs
.Lk1_kinit:
        mov     %r13, %r10         # k counter = nk
        mov     %r9,  %r11         # r11 = start of B row 0
.Lk1_kloop:
        test    %r10, %r10
        jz      .Lk1_kdone
        vbroadcastsd (%rdx), %ymm1    # ymm1 = A[i][k]
        add     $8, %rdx
        mov     %r11, %rax         # column cursor into B row k
        mov     %r14, %rcx         # columns to process
        mov     %rsi, %rbx         # acc row cursor
.Lk1_av:
        cmp     $4, %rcx
        jl      .Lk1_as
        vmovupd (%rax), %ymm3      # B[k][j..j+3]
        vmovupd (%rbx), %ymm2      # acc
        vfmadd231pd %ymm1, %ymm3, %ymm2
        vmovupd %ymm2, (%rbx)
        add     $32, %rax
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk1_av
.Lk1_as:
        test    %rcx, %rcx
        jz      .Lk1_knext
        vmovsd      (%rbx), %xmm2
        vfmadd231sd (%rax), %xmm1, %xmm2
        vmovsd  %xmm2, (%rbx)
        add     $8, %rax
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk1_as
.Lk1_knext:
        add     %r12, %r11         # advance B by one full row (once per k)
        dec     %r10
        jmp     .Lk1_kloop
.Lk1_kdone:
        add     %r12, %rsi         # next row of E
        dec     %rdi
        jnz     .Lk1_row

# -----------------------------------------------------------------------
#  kernel 2 :  F = C * D        rows = nj   inner = nm   cols = nl
# -----------------------------------------------------------------------
        mov     64(%rsp), %rsi     # F
        mov     72(%rsp), %rdx     # C
        mov     80(%rsp), %r9      # D
        mov     24(%rsp), %r14     # nl
        mov     32(%rsp), %r13     # nm
        mov     %r14, %r12
        shl     $3, %r12           # r12 = 8*nl
        mov     8(%rsp),  %rdi     # row counter = nj
.Lk2_row:
        mov     %r14, %rcx
        mov     %rsi, %rbx
        vxorps  %ymm0, %ymm0, %ymm0
.Lk2_zv:
        cmp     $4, %rcx
        jl      .Lk2_zs
        vmovupd %ymm0, (%rbx)
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk2_zv
.Lk2_zs:
        test    %rcx, %rcx
        jz      .Lk2_kinit
        vmovsd  %xmm0, (%rbx)
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk2_zs
.Lk2_kinit:
        mov     %r13, %r10         # k counter = nm
        mov     %r9,  %r11         # start of D row 0
.Lk2_kloop:
        test    %r10, %r10
        jz      .Lk2_kdone
        vbroadcastsd (%rdx), %ymm1    # ymm1 = C[i][k]
        add     $8, %rdx
        mov     %r11, %rax
        mov     %r14, %rcx
        mov     %rsi, %rbx
.Lk2_av:
        cmp     $4, %rcx
        jl      .Lk2_as
        vmovupd (%rax), %ymm3      # D[k][j..j+3]
        vmovupd (%rbx), %ymm2
        vfmadd231pd %ymm1, %ymm3, %ymm2
        vmovupd %ymm2, (%rbx)
        add     $32, %rax
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk2_av
.Lk2_as:
        test    %rcx, %rcx
        jz      .Lk2_knext
        vmovsd      (%rbx), %xmm2
        vfmadd231sd (%rax), %xmm1, %xmm2
        vmovsd  %xmm2, (%rbx)
        add     $8, %rax
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk2_as
.Lk2_knext:
        add     %r12, %r11         # next row of D
        dec     %r10
        jmp     .Lk2_kloop
.Lk2_kdone:
        add     %r12, %rsi         # next row of F
        dec     %rdi
        jnz     .Lk2_row

# -----------------------------------------------------------------------
#  kernel 3 :  G = E * F        rows = ni   inner = nj   cols = nl
# -----------------------------------------------------------------------
        mov     88(%rsp), %rsi     # G
        mov     40(%rsp), %rdx     # E
        mov     64(%rsp), %r9      # F
        mov     24(%rsp), %r14     # nl
        mov     8(%rsp),  %r13     # nj (inner dimension)
        mov     %r14, %r12
        shl     $3, %r12           # r12 = 8*nl
        mov     0(%rsp),  %rdi     # row counter = ni
.Lk3_row:
        mov     %r14, %rcx
        mov     %rsi, %rbx
        vxorps  %ymm0, %ymm0, %ymm0
.Lk3_zv:
        cmp     $4, %rcx
        jl      .Lk3_zs
        vmovupd %ymm0, (%rbx)
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk3_zv
.Lk3_zs:
        test    %rcx, %rcx
        jz      .Lk3_kinit
        vmovsd  %xmm0, (%rbx)
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk3_zs
.Lk3_kinit:
        mov     %r13, %r10         # k counter = nj
        mov     %r9,  %r11         # start of F row 0
.Lk3_kloop:
        test    %r10, %r10
        jz      .Lk3_kdone
        vbroadcastsd (%rdx), %ymm1    # ymm1 = E[i][k]
        add     $8, %rdx
        mov     %r11, %rax
        mov     %r14, %rcx
        mov     %rsi, %rbx
.Lk3_av:
        cmp     $4, %rcx
        jl      .Lk3_as
        vmovupd (%rax), %ymm3      # F[k][j..j+3]
        vmovupd (%rbx), %ymm2
        vfmadd231pd %ymm1, %ymm3, %ymm2
        vmovupd %ymm2, (%rbx)
        add     $32, %rax
        add     $32, %rbx
        sub     $4, %rcx
        jmp     .Lk3_av
.Lk3_as:
        test    %rcx, %rcx
        jz      .Lk3_knext
        vmovsd      (%rbx), %xmm2
        vfmadd231sd (%rax), %xmm1, %xmm2
        vmovsd  %xmm2, (%rbx)
        add     $8, %rax
        add     $8, %rbx
        dec     %rcx
        jmp     .Lk3_as
.Lk3_knext:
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
