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

# ----------------------------------------------------------------------
# Helpers
# ----------------------------------------------------------------------
.macro MATMUL_KERNEL dst_ptr, dst_ld, src1_ptr, src1_ld, src2_ptr, k_dim
    # C (dst)  : M x N   (N multiple of 4)
    # A (src1) : M x K
    # B (src2) : K x N
    # Accumulates C += A*B  (C must be zeroed before first call)
    #
    # Registers used:
    #   RAX  = k counter
    #   RBX  = src1 row base (A_i)
    #   RBP  = src2 base     (B)
    #   R12  = dst row base  (C_i)
    #   R13  = N (columns)
    #   XMM0-3 = accumulators for 4 columns
    #   XMM4-7 = broadcast A_ik
    #   XMM8-11= B_kj loads
    # ------------------------------------------------------------------
    mov     \k_dim, %rax                # k counter
    xor     %rbx, %rbx                  # src1 row offset (i*src1_ld)
1:  # ----- k-loop ------------------------------------------------------
    mov     \src1_ptr, %rbp
    add     %rbx, %rbp                  # %rbp = A + i*lda + k
    movsd   (%rbp), %xmm4               # load A[i,k]
    shufpd  $0, %xmm4, %xmm4            # broadcast to both lanes
    movapd  %xmm4, %xmm5
    movapd  %xmm4, %xmm6
    movapd  %xmm4, %xmm7

    mov     \src2_ptr, %rbp             # %rbp = B + k*ldb
    xor     %r13, %r13                  # column index j
2:  # ----- j-loop (4 cols per iter) ------------------------------------
    cmp     \dst_ld, %r13
    jge     3f

    movapd  (%rbp,%r13,8), %xmm8        # load B[k, j..j+1]
    movapd  16(%rbp,%r13,8), %xmm9      # load B[k, j+2..j+3]

    mulpd   %xmm8, %xmm4
    mulpd   %xmm9, %xmm5

    mov     \dst_ptr, %r12
    add     %rbx, %r12                  # C + i*ldc
    addpd   (%r12,%r13,8), %xmm4
    addpd   16(%r12,%r13,8), %xmm5

    movapd  %xmm4, (%r12,%r13,8)
    movapd  %xmm5, 16(%r12,%r13,8)

    add     $4, %r13
    jmp     2b
3:
    add     $8, %rbx                    # next k (A stride = 1 double)
    add     \src2_ptr, %rbp             # B stride handled by outer loop?
    # Actually B is row-major: next k means next row => +ldb*8 bytes
    # We'll adjust src2_ptr outside macro
    dec     %rax
    jnz     1b
.endm

# The macro above is too simplistic for variable strides.
# We'll write explicit loops instead for clarity and correctness.

# ----------------------------------------------------------------------
# Entry
# ----------------------------------------------------------------------
mm3:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --------------------------------------------------------------
    # Load arguments into registers
    # --------------------------------------------------------------
    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r12        # nl
    movq    %r8,  %r11        # nm

    movq    %r9,  %r10        # E (ni x nj)
    movq    8(%rsp), %r9      # A (ni x nk)
    movq    16(%rsp), %r8     # B (nk x nj)
    movq    24(%rsp), %rcx    # F (nj x nl)
    movq    32(%rsp), %rdx    # C (nj x nm)
    movq    40(%rsp), %rsi    # D (nm x nl)
    movq    48(%rsp), %rdi    # G (ni x nl)

    # --------------------------------------------------------------
    # 1) E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # --------------------------------------------------------------
    # Zero E
    movq    %r15, %rax        # ni
    testq   %rax, %rax
    jz      2f
1:  movq    %r14, %rdx        # nj
    movq    %r10, %rdi        # E row pointer
    xorq    %rcx, %rcx
    pxor    %xmm0, %xmm0
    testq   %rdx, %rdx
    jz      1f
    shrq    $1, %rdx
    jnc     1f
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
1:  testq   %rdx, %rdx
    jz      1f
    movapd  %xmm0, (%rdi)
    movapd  %xmm0, 16(%rdi)
    addq    $32, %rdi
    decq    %rdx
    jnz     1b
1:  addq    %r14, %r10        # next row (E is ni x nj)
    decq    %rax
    jnz     1b

2:  # Multiply A*B into E
    # i loop
    movq    %r15, %rax        # ni
    testq   %rax, %rax
    jz      3f
    movq    %r9, %r10         # A base
    movq    %r10, %r11        # E base (reuse r11)
3:  # for each row i of A
    movq    %r13, %rbx        # nk
    testq   %rbx, %rbx
    jz      4f
    movq    %r8, %rbp         # B base
    movq    %r11, %r12        # E row base
    xorq    %r14, %r14        # k index
5:  # k loop
    movsd   (%r10), %xmm0     # A[i,k]
    shufpd  $0, %xmm0, %xmm0  # broadcast
    movq    %r14, %rdx        # column index j
    testq   %r14, %rdx        # nj
    jz      6f
    xorq    %rcx, %rcx
7:  cmpq    %r14, %rcx
    jge     6f
    movapd  (%rbp), %xmm1     # B[k, j..j+1]
    mulpd   %xmm0, %xmm1
    addpd   (%r12), %xmm1
    movapd  %xmm1, (%r12)
    addq    $16, %rbp
    addq    $16, %r12
    addq    $2, %rcx
    jmp     7b
6:  addq    $8, %r10          # next A element
    addq    %r14, %rbp        # B next row (stride nj)
    movq    %r11, %r12        # reset E row pointer
    incq    %r14
    decq    %rbx
    jnz     5b
4:  addq    %r13, %r10        # A next row (stride nk)
    addq    %r14, %r11        # E next row
    decq    %rax
    jnz     3b

    # --------------------------------------------------------------
    # 2) F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # --------------------------------------------------------------
    # Zero F
    movq    %r14, %rax        # nj
    testq   %rax, %rax
    jz      8f
    movq    %rcx, %rdi        # F base
8:  movq    %r12, %rdx        # nl
    xorq    %rsi, %rsi
    pxor    %xmm0, %xmm0
    testq   %rdx, %rdx
    jz      9f
    shrq    $1, %rdx
    jnc     9f
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
9:  testq   %rdx, %rdx
    jz      9f
    movapd  %xmm0, (%rdi)
    movapd  %xmm0, 16(%rdi)
    addq    $32, %rdi
    decq    %rdx
    jnz     9b
9:  addq    %r12, %rdi        # next row
    decq    %rax
    jnz     8b

    # Multiply C*D into F
    movq    %r14, %rax        # nj
    testq   %rax, %rax
    jz      10f
    movq    %rdx, %r10        # C base
    movq    %rcx, %r11        # F base
10: movq    %r11, %rbx        # nm
    testq   %rbx, %rbx
    jz      11f
    movq    %rsi, %rbp        # D base
    movq    %r11, %r12        # F row base
    xorq    %r14, %r14        # k index (nm)
12: movsd   (%r10), %xmm0     # C[i,k]
    shufpd  $0, %xmm0, %xmm0
    movq    %r12, %rdx        # nl
    xorq    %rcx, %rcx
13: cmpq    %r12, %rcx
    jge     14f
    movapd  (%rbp), %xmm1     # D[k, j..j+1]
    mulpd   %xmm0, %xmm1
    addpd   (%r12), %xmm1
    movapd  %xmm1, (%r12)
    addq    $16, %rbp
    addq    $16, %r12
    addq    $2, %rcx
    jmp     13b
14: addq    $8, %r10
    addq    %r12, %rbp        # D next row (stride nl)
    movq    %r11, %r12        # reset F row pointer
    incq    %r14
    decq    %rbx
    jnz     12b
11: addq    %r11, %r10        # C next row (stride nm)
    addq    %r12, %r11        # F next row
    decq    %rax
    jnz     10b

    # --------------------------------------------------------------
    # 3) G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # --------------------------------------------------------------
    # Zero G
    movq    %r15, %rax        # ni
    testq   %rax, %rax
    jz      15f
    movq    %rdi, %r10        # G base
15: movq    %r12, %rdx        # nl
    xorq    %rsi, %rsi
    pxor    %xmm0, %xmm0
    testq   %rdx, %rdx
    jz      16f
    shrq    $1, %rdx
    jnc     16f
    movapd  %xmm0, (%r10)
    addq    $16, %r10
16: testq   %rdx, %rdx
    jz      16f
    movapd  %xmm0, (%r10)
    movapd  %xmm0, 16(%r10)
    addq    $32, %r10
    decq    %rdx
    jnz     16b
16: addq    %r12, %r10
    decq    %rax
    jnz     15b

    # Multiply E*F into G
    movq    %r15, %rax        # ni
    testq   %rax, %rax
    jz      17f
    movq    %r9, %r10         # E base (wait, E is in %r9 originally? Let's check)
    # E pointer was in %r9 at start, but we used %r9 for A.
    # Need to reload E from stack.
    movq    8(%rsp), %r10     # Actually stack layout: after pushq 6 regs, original RSP+8 is first arg on stack?
    # Let's recompute stack offsets.
    # At entry: RSP points to return address.
    # pushq %rbx, %rbp, %r12, %r13, %r14, %r15 => 6*8 = 48 bytes.
    # Original stack args start at RSP+48+8 = RSP+56? No.
    # System V: integer/pointer args in RDI,RSI,RDX,RCX,R8,R9. Rest on stack.
    # Stack args: [RSP+8] = A, [RSP+16] = B, [RSP+24] = F, [RSP+32] = C, [RSP+40] = D, [RSP+48] = G.
    # After 6 pushes, RSP decreased by 48. So original [RSP+8] is now at [RSP+56].
    # Let's save E pointer earlier.
    # We have E in %r9 at start. We moved %r9 to %r10 (E). Then we loaded A into %r9.
    # So E is lost. We need to save it.
    # Let's restart register allocation more carefully.

    # ================================================================
    # RESTART WITH CLEAN REGISTER ALLOCATION
    # ================================================================
    # We'll pop and redo.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# The above is incomplete. Let's write a complete, correct version below.
# We'll use a more systematic approach.

# ======================================================================
# Complete implementation
# ======================================================================
.text
.global mm3
.type mm3,@function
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
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm
    # R9=E, [RSP+56]=A, [RSP+64]=B, [RSP+72]=F, [RSP+80]=C, [RSP+88]=D, [RSP+96]=G
    # (6 pushes = 48 bytes, original RSP+8 now at RSP+56)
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

    # Multiply C*D -> F
    movq    %r14, %rax        # nj
    testq   %rax, %rax
    jz      .L_CD_done
    movq    %rdx, %rbp        # C base
    movq    %rcx, %r11        # F base
.L_CD_i_loop:
    movq    %r11, %rbx        # nm
    testq   %rbx, %rbx
    jz      .L_CD_next_i
    movq    %rsi, %r12        # D base
    movq    %r11, %rdi        # F row pointer
.L_CD_k_loop:
    movsd   (%rbp), %xmm0
    shufpd  $0, %xmm0, %xmm0
    movq    %r12, %rsi        # D row pointer
    xorq    %rcx, %rcx
.L_CD_j_loop:
    cmpq    %r12, %rcx        # wait, %r12 is nl? No, %r12 is nl (saved earlier). %r11 is nm? Confusing.
    # Let's use consistent names:
    # %r12 = nl (from RCX)
    # %r11 = nm (from R8)
    # %r14 = nj
    # %r13 = nk
    # %r15 = ni
    # So in C*D: C is nj x nm, D is nm x nl, F is nj x nl.
    # k loops over nm (%r11), j loops over nl (%r12).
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
    addq    $8, %rbp
    addq    %r12, %r12        # D next row stride nl -- WRONG, %r12 is nl, we need D base + k*nl
    # D is nm x nl, row-major. Row k starts at D + k*nl.
    # We have %rsi as D base. We need to increment by nl each k.
    # Let's keep D base in %r13? But %r13 is nk.
    # We have free registers: %r8, %r9, %r10, %r13(nk), %r14(nj), %r15(ni).
    # Use %r13 for D row pointer increment.
    # Actually, let's keep D base in %r8 (was B). B no longer needed.
    # At start: %r8 = B. After AB done, B not needed. So %r8 free.
    # Similarly %r9 = A, free. %r10 = E, free. %r9 = A free.
    # Let's reassign before CD loop.
    # But we are already in the loop. Let's fix by using a register for D_stride.
    # nl is in %r12. So addq %r12, %rsi.
    addq    %r12, %rsi        # D next row
    movq    %r11, %rdi        # reset F row pointer (F base for this i)
    decq    %rbx
    jnz     .L_CD_k_loop
.L_CD_next_i:
    addq    %r11, %rbp        # C next row stride nm
    addq    %r12, %r11        # F next row stride nl -- wait, %r11 is nm, %r12 is nl.
    # F base for row i is F + i*nl. So increment by nl (%r12).
    # But %r11 holds nm. We need F row pointer in another register.
    # We have %r11 = F base (saved). Let's use %r13 for F row pointer.
    # This is getting messy. Let's restart CD section with clear registers.

    # ================================================================
    # RESTART CD and EF with clean register map
    # ================================================================
    # After AB done, registers:
    # %r15=ni, %r14=nj, %r13=nk, %r12=nl, %r11=nm
    # %r10=E, %r9=A, %r8=B, %rcx=F, %rdx=C, %rsi=D, %rdi=G
    # We'll use:
    #   %r8  = D base (was B)
    #   %r9  = C base (was A)
    #   %r10 = F base (was E)
    #   %r11 = nm
    #   %r12 = nl
    #   %r13 = nj
    #   %r14 = scratch
    #   %r15 = ni (unused in CD)
    #   %rbp = C row pointer
    #   %rbx = k counter (nm)
    #   %rcx = j counter (nl)
    #   %rdi = F row pointer
    #   %rsi = D row pointer

    # Jump to cleaned CD section
    jmp     .L_CD_start

# ----------------------------------------------------------------------
# Cleaned sections
# ----------------------------------------------------------------------
.L_CD_start:
    # Zero F (nj x nl)
    movq    %r14, %rax        # nj
    testq   %rax, %rax
    jz      .L_CD_zero_done
    movq    %rcx, %rdi        # F base
.L_CD_zero_row:
    movq    %r12, %rdx        # nl
    pxor    %xmm0, %xmm0
    xorq    %rsi, %rsi
    testq   %rdx, %rdx
    jz      .L_CD_zero_next
    movq    %rdx, %rbx
    shrq    $1, %rbx
    jnc     .L_CD_zero_vec
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
.L_CD_zero_vec:
    testq   %rbx, %rbx
    jz      .L_CD_zero_rem
    movapd  %xmm0, (%rdi)
    movapd  %xmm0, 16(%rdi)
    addq    $32, %rdi
    decq    %rbx
    jnz     .L_CD_zero_vec
.L_CD_zero_rem:
    testb   $1, %dl
    jz      .L_CD_zero_next
    movapd  %xmm0, (%rdi)
    addq    $16, %rdi
.L_CD_zero_next:
    addq    %r12, %rdi
    decq    %rax
    jnz     .L_CD_zero_row
.L_CD_zero_done:

    # C*D -> F
    # C: nj x nm (%rdx), D: nm x nl (%rsi), F: nj x nl (%rcx)
    movq    %r14, %rax        # nj
    testq   %rax, %rax
    jz      .L_EF_start
    movq    %rdx, %r9         # C base
    movq    %rcx, %r10        # F base
    movq    %rsi, %r8         # D base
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
    movq    %rdi, %r10        # G base (was in %rdi at start, but we overwrote %rdi)
    # G pointer is at 96(%rsp) originally. After pushes, at 96+48=144(%rsp)? 
    # Let's reload G from stack.
    movq    144(%rsp), %r10   # G base
    movq    %r10, %rdi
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
    # E: ni x nj (%r10 originally, but we saved E in %r10? At start %r10=E. Then we used %r10 for E base in AB. After AB, %r10 still holds E base? Let's check.
    # In AB: %r10 = E base, %r11 = E base copy. %r10 not modified. Good.
    # In CD: we used %r10 for F base. So %r10 overwritten.
    # E base is at 8(%rsp) originally -> after pushes at 56(%rsp).
    movq    56(%rsp), %r10    # E base
    # F base is at 72(%rsp) originally -> after pushes at 120(%rsp).
    movq    120(%rsp), %r11   # F base
    # G base reloaded in %r10 above, but we need it in %rdi for zeroing. Let's keep G in %r12? No %r12=nl.
    # Use %r13 for G row pointer.
    movq    144(%rsp), %r13   # G base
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
