# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# SysV AMD64 args:
#  rdi = ni
#  rsi = nj
#  rdx = nk
#  rcx = nl
#  r8  = nm
#  r9  = E
#  [rsp+8]  = A   (stack arg 1, at rbp+16 after prologue)
#  [rsp+16] = B
#  [rsp+24] = F
#  [rsp+32] = C
#  [rsp+40] = D
#  [rsp+48] = G
#
# Computes:
#   E = A * B      (ni x nk) * (nk x nj) -> ni x nj
#   F = C * D      (nj x nm) * (nm x nl) -> nj x nl
#   G = E * F      (ni x nj) * (nj x nl) -> ni x nl
#
# Simple scalar triple-loop implementation (i-k-j order) for correctness
# and reasonable performance using straightforward FP ops.

.globl mm3
.type mm3, @function

mm3:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Save incoming register args into a stack block for easy, stable access.
    sub $96, %rsp
    # layout (offsets from current %rsp):
    #  0  ni
    #  8  nj
    #  16 nk
    #  24 nl
    #  32 nm
    #  40 E
    #  48 A
    #  56 B
    #  64 F
    #  72 C
    #  80 D
    #  88 G
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8,  32(%rsp)
    mov %r9,  40(%rsp)
    mov 16(%rbp), %rax   # A (first stack arg)
    mov %rax, 48(%rsp)
    mov 24(%rbp), %rax   # B
    mov %rax, 56(%rsp)
    mov 32(%rbp), %rax   # F
    mov %rax, 64(%rsp)
    mov 40(%rbp), %rax   # C
    mov %rax, 72(%rsp)
    mov 48(%rbp), %rax   # D
    mov %rax, 80(%rsp)
    mov 56(%rbp), %rax   # G
    mov %rax, 88(%rsp)

    # -----------------------------
    # Step 1: E = A * B  (ni x nk) * (nk x nj) -> ni x nj
    #   A: ni x nk, row-major, stride nk
    #   B: nk x nj, row-major, stride nj
    #   E: ni x nj, row-major, stride nj
    # -----------------------------
    mov 0(%rsp), %rdi     # ni
    mov 8(%rsp), %rsi     # nj
    mov 16(%rsp), %rdx    # nk
    mov 48(%rsp), %r10    # A
    mov 56(%rsp), %r11    # B
    mov 40(%rsp), %r12    # E (output)

    xor %r13, %r13        # i = 0
.L1_i:
    cmp %rdi, %r13
    jge .L1_done

    xor %r14, %r14        # j = 0
.L1_j:
    cmp %rsi, %r14
    jge .L1_i_next

    vxorpd %xmm0, %xmm0, %xmm0   # accumulator
    xor %r15, %r15               # k = 0

    mov %r13, %r8
    imul %rdx, %r8          # r8 = i*nk  (A row base)
    mov %r14, %r9           # r9 = j     (B col index)

.L1_k:
    cmp %rdx, %r15
    jge .L1_k_done

    # A[i,k] = A + (r8 + k)*8
    lea (%r8, %r15), %rax
    lea (%r10, %rax, 8), %rax
    vmovsd (%rax), %xmm1

    # B[k,j] = B + (k*nj + j)*8
    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rax
    vmovsd (%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %r15
    jmp .L1_k

.L1_k_done:
    # store E[i,j] = E + (i*nj+j)*8
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    lea (%r12, %rax, 8), %rax
    vmovsd %xmm0, (%rax)

    inc %r14
    jmp .L1_j

.L1_i_next:
    inc %r13
    jmp .L1_i

.L1_done:

    # -----------------------------
    # Step 2: F = C * D  (nj x nm) * (nm x nl) -> nj x nl
    #   C: nj x nm, stride nm
    #   D: nm x nl, stride nl
    #   F: nj x nl, stride nl
    # -----------------------------
    mov 8(%rsp), %rdi     # nj
    mov 24(%rsp), %rsi    # nl
    mov 32(%rsp), %rdx    # nm
    mov 72(%rsp), %r10    # C
    mov 80(%rsp), %r11    # D
    mov 64(%rsp), %r12    # F (output)

    xor %r13, %r13        # i = 0 (row of C / F)
.L2_i:
    cmp %rdi, %r13
    jge .L2_done

    xor %r14, %r14        # j = 0 (col of F / D)
.L2_j:
    cmp %rsi, %r14
    jge .L2_i_next

    vxorpd %xmm0, %xmm0, %xmm0
    xor %r15, %r15

    mov %r13, %r8
    imul %rdx, %r8          # r8 = i*nm (C row base)
    mov %r14, %r9           # r9 = j (D col index)

.L2_k:
    cmp %rdx, %r15
    jge .L2_k_done

    lea (%r8, %r15), %rax
    lea (%r10, %rax, 8), %rax
    vmovsd (%rax), %xmm1

    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rax
    vmovsd (%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %r15
    jmp .L2_k

.L2_k_done:
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    lea (%r12, %rax, 8), %rax
    vmovsd %xmm0, (%rax)

    inc %r14
    jmp .L2_j

.L2_i_next:
    inc %r13
    jmp .L2_i

.L2_done:

    # -----------------------------
    # Step 3: G = E * F  (ni x nj) * (nj x nl) -> ni x nl
    #   E: ni x nj, stride nj
    #   F: nj x nl, stride nl
    #   G: ni x nl, stride nl
    # -----------------------------
    mov 0(%rsp), %rdi     # ni
    mov 24(%rsp), %rsi    # nl
    mov 8(%rsp), %rdx     # nj
    mov 40(%rsp), %r10    # E
    mov 64(%rsp), %r11    # F
    mov 88(%rsp), %r12    # G (output)

    xor %r13, %r13        # i = 0
.L3_i:
    cmp %rdi, %r13
    jge .L3_done

    xor %r14, %r14        # j = 0 (column of G, i.e. l index)
.L3_j:
    cmp %rsi, %r14
    jge .L3_i_next

    vxorpd %xmm0, %xmm0, %xmm0
    xor %r15, %r15

    mov %r13, %r8
    imul %rdx, %r8          # r8 = i*nj (E row base)
    mov %r14, %r9           # r9 = l index (F col)

.L3_k:
    cmp %rdx, %r15
    jge .L3_k_done

    lea (%r8, %r15), %rax
    lea (%r10, %rax, 8), %rax
    vmovsd (%rax), %xmm1

    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rax
    vmovsd (%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %r15
    jmp .L3_k

.L3_k_done:
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    lea (%r12, %rax, 8), %rax
    vmovsd %xmm0, (%rax)

    inc %r14
    jmp .L3_j

.L3_i_next:
    inc %r13
    jmp .L3_i

.L3_done:

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
