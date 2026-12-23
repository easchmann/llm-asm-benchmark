.text
.global mm3
.type mm3,@function

# ======================================================================
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Computes G = (A*B)*(C*D)  with
#   A : ni x nk     B : nk x nj   => E = A*B : ni x nj
#   C : nj x nm     D : nm x nl   => F = C*D : nj x nl
#   G = E*F : ni x nl
# All matrices row-major.  E & F can be used as scratch.
# No overlapping pointers.  Sizes >= 1.
# ======================================================================

# Argument mapping (System V AMD64 ABI)
# RDI  = ni          RSI  = nj          RDX  = nk
# RCX  = nl          R8   = nm
# R9   = E           [RSP+8]  = A      [RSP+16] = B
# [RSP+24] = F       [RSP+32] = C      [RSP+40] = D
# [RSP+48] = G
#
# After pushing 6 callee-saved regs (48 bytes), stack args are at:
# [RSP+56] = A, [RSP+64] = B, [RSP+72] = F, [RSP+80] = C,
# [RSP+88] = D, [RSP+96] = G

mm3:
    # --------------------------------------------------------------
    # Prologue: save callee-saved registers
    # --------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --------------------------------------------------------------
    # Load arguments into named registers
    # --------------------------------------------------------------
    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r12        # nl
    movq    %r8,  %r11        # nm

    movq    %r9,  %r10        # E (ni x nj)
    movq    56(%rsp), %r9     # A (ni x nk)
    movq    64(%rsp), %r8     # B (nk x nj)
    movq    72(%rsp), %rcx    # F (nj x nl)
    movq    80(%rsp), %rdx    # C (nj x nm)
    movq    88(%rsp), %rsi    # D (nm x nl)
    movq    96(%rsp), %rdi    # G (ni x nl)

    # ==================================================================
    # 1) E = A * B   (ni x nj)
    # ==================================================================
    # Zero E (ni rows, nj cols)
    movq    %r15, %rax        # ni
    testq   %rax, %rax
    jz      .L_E_zero_done
    movq    %r10, %rdi        # E base
.L_E_zero_row:
    movq    %r14, %rdx        # nj
    pxor    %xmm0, %xmm0
    xorq    %rcx, %rcx
    testq   %rdx, %rdx
    jz      .L_E_zero_next_row
    # vectorized zero: 2 doubles per iter
    movq    %rdx, %rbx
    shrq    $1, %rbx
    jnc     .L_E_zero_vec_loop
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
.L_E_zero_vec_loop:
    testq   %rbx, %rbx
    jz      .L_E_zero_remain
    movapd  %xmm0, (%rdi)
    movapd  %xmm0, 16(%rdi)
    addq    $32, %rdi
    decq    %rbx
    jnz     .L_E_zero_vec_loop
.L_E_zero_remain:
    testb   $1, %dl
    jz      .L_E_zero_next_row
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
.L_E_zero_next_row:
    addq    %r14, %rdi        # next row (nj elements)
    decq    %rax
    jnz     .L_E_zero_row
.L_E_zero_done:

    # Multiply: for i in 0..ni-1, for k in 0..nk-1, for j in 0..nj-1 step 2
    movq    %r15, %rax        # ni
    testq   %rax, %rax
    jz      .L_AB_done
    movq    %r9, %rbp         # A base
    movq    %r10, %r11        # E base (save)
.L_AB_i_loop:
    movq    %r13, %rbx        # nk
    testq   %rbx, %rbx
    jz      .L_AB_next_i
    movq    %r8, %r12         # B base
    movq    %r11, %rdi        # E row pointer
.L_AB_k_loop:
    # load A[i,k] broadcast
    movsd   (%rbp), %xmm0
    shufpd  $0, %xmm0, %xmm0
    movq    %r12, %rsi        # B row pointer
    xorq    %rcx, %rcx        # j index
.L_AB_j_loop:
    cmpq    %r14, %rcx
    jge     .L_AB_k_next
    movapd  (%rsi), %xmm1     # B[k, j..j+1]
    mulpd   %xmm0, %xmm1
    addpd   (%rdi), %xmm1
    movapd  %xmm1, (%rdi)
    addq    $16, %rsi
    addq    $16, %rdi
    addq    $2, %rcx
    jmp     .L_AB_j_loop
.L_AB_k_next:
    addq    $8, %rbp          # A next column
    addq    %r14, %r12        # B next row (stride nj)
    movq    %r11, %rdi        # reset E row pointer
    decq    %rbx
    jnz     .L_AB_k_loop
.L_AB_next_i:
    addq    %r13, %rbp        # A next row (stride nk)
    addq    %r14, %r11        # E next row
    decq    %rax
    jnz     .L_AB_i_loop
.L_AB_done:

    # ==================================================================
    # 2) F = C * D   (nj x nl)
    # ==================================================================
    # Zero F (nj rows, nl cols)
    movq    %r14, %rax        # nj
    testq   %rax, %rax
    jz      .L_F_zero_done
    movq    %rcx, %rdi        # F base
.L_F_zero_row:
    movq    %r12, %rdx        # nl
    pxor    %xmm0, %xmm0
    xorq    %rsi, %rsi
    testq   %rdx, %rdx
    jz      .L_F_zero_next_row
    movq    %rdx, %rbx
    shrq    $1, %rbx
    jnc     .L_F_zero_vec_loop
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
.L_F_zero_vec_loop:
    testq   %rbx, %rbx
    jz      .L_F_zero_remain
    movapd  %xmm0, (%rdi)
    movapd  %xmm0, 16(%rdi)
    addq    $32, %rdi
    decq    %rbx
    jnz     .L_F_zero_vec_loop
.L_F_zero_remain:
    testb   $1, %dl
    jz      .L_F_zero_next_row
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
.L_F_zero_next_row:
    addq    %r12, %rdi
    decq    %rax
    jnz     .L_F_zero_row
.L_F_zero_done:

    # C*D -> F
    # C: nj x nm (%rdx), D: nm x nl (%rsi), F: nj x nl (%rcx)
    # Registers after AB:
    # %r15=ni, %r14=nj, %r13=nk, %r12=nl, %r11=nm
    # %r10=E, %r9=A, %r8=B, %rcx=F, %rdx=C, %rsi=D, %rdi=G
    # Reassign for CD:
    #   %r8  = D base
    #   %r9  = C base
    #   %r10 = F base
    movq    %rsi, %r8         # D base
    movq    %rdx, %r9         # C base
    movq    %rcx, %r10        # F base

    movq    %r14, %rax        # nj
    testq   %rax, %rax
    jz      .L_EF_start
.L_CD_i_loop:
    movq    %r11, %rbx        # nm
    testq   %rbx, %rbx
    jz      .L_CD_i_next
    movq    %r9, %rbp         # C row pointer
    movq    %r10, %rdi        # F row pointer
.L_CD_k_loop:
    movsd   (%rbp), %xmm0
    shufpd  $0, %xmm0, %xmm0
    movq    %r8, %rsi         # D row pointer for this k
    xorq    %rcx, %rcx        # j index
.L_CD_j_loop:
    cmpq    %r12, %rcx        # nl
    jge     .L_CD_k_next
    movapd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    addpd   (%rdi), %xmm1
    movapd  %xmm1, (%rdi)
    addq    $16, %rsi
    addq    $16, %rdi
    addq    $2, %rcx
    jmp     .L_CD_j_loop
.L_CD_k_next:
    addq    $8, %rbp          # C next column
    addq    %r12, %r8         # D next row (stride nl)
    movq    %r10, %rdi        # reset F row pointer
    decq    %rbx
    jnz     .L_CD_k_loop
.L_CD_i_next:
    addq    %r11, %r9         # C next row (stride nm)
    addq    %r12, %r10        # F next row (stride nl)
    decq    %rax
    jnz     .L_CD_i_loop

# ==================================================================
# 3) G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
# ==================================================================
.L_EF_start:
    # Zero G (ni x nl)
    movq    %r15, %rax        # ni
    testq   %rax, %rax
    jz      .L_EF_zero_done
    movq    96(%rsp), %r13    # G base (reload from stack)
    movq    %r13, %rdi
.L_EF_zero_row:
    movq    %r12, %rdx        # nl
    pxor    %xmm0, %xmm0
    xorq    %rsi, %rsi
    testq   %rdx, %rdx
    jz      .L_EF_zero_next
    movq    %rdx, %rbx
    shrq    $1, %rbx
    jnc     .L_EF_zero_vec
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
.L_EF_zero_vec:
    testq   %rbx, %rbx
    jz      .L_EF_zero_rem
    movapd  %xmm0, (%rdi)
    movapd  %xmm0, 16(%rdi)
    addq    $32, %rdi
    decq    %rbx
    jnz     .L_EF_zero_vec
.L_EF_zero_rem:
    testb   $1, %dl
    jz      .L_EF_zero_next
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
.L_EF_zero_next:
    addq    %r12, %rdi
    decq    %rax
    jnz     .L_EF_zero_row
.L_EF_zero_done:

    # E*F -> G
    # E: ni x nj (at 56(%rsp)), F: nj x nl (at 72(%rsp)), G: ni x nl (at 96(%rsp))
    movq    56(%rsp), %r10    # E base
    movq    72(%rsp), %r11    # F base
    movq    96(%rsp), %r13    # G base
    movq    %r15, %rax        # ni
    testq   %rax, %rax
    jz      .L_done
.L_EF_i_loop:
    movq    %r14, %rbx        # nj
    testq   %rbx, %rbx
    jz      .L_EF_i_next
    movq    %r10, %rbp        # E row pointer
    movq    %r13, %rdi        # G row pointer
.L_EF_k_loop:
    movsd   (%rbp), %xmm0
    shufpd  $0, %xmm0, %xmm0
    movq    %r11, %rsi        # F row pointer
    xorq    %rcx, %rcx
.L_EF_j_loop:
    cmpq    %r12, %rcx        # nl
    jge     .L_EF_k_next
    movapd  (%rsi), %xmm1
    mulpd   %xmm0, %xmm1
    addpd   (%rdi), %xmm1
    movapd  %xmm1, (%rdi)
    addq    $16, %rsi
    addq    $16, %rdi
    addq    $2, %rcx
    jmp     .L_EF_j_loop
.L_EF_k_next:
    addq    $8, %rbp          # E next column
    addq    %r12, %r11        # F next row (stride nl)
    movq    %r13, %rdi        # reset G row pointer
    decq    %rbx
    jnz     .L_EF_k_loop
.L_EF_i_next:
    addq    %r14, %r10        # E next row (stride nj)
    addq    %r12, %r13        # G next row (stride nl)
    decq    %rax
    jnz     .L_EF_i_loop

.L_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
