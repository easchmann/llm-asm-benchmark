# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Arguments (System V AMD64):
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# stack (at entry): 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F,
#                    32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G
#
# Computes E = A*B (ni x nk * nk x nj = ni x nj)
#          F = C*D (nj x nm * nm x nl = nj x nl)
#          G = E*F (ni x nj * nj x nl = ni x nl)

    .text
    .globl mm3
    .type mm3,@function

mm3:
    # Load the stack arguments first, before touching rsp.
    mov 8(%rsp), %r10     # A
    mov 16(%rsp), %r11    # B
    mov 24(%rsp), %r12    # F
    mov 32(%rsp), %r13    # C
    mov 40(%rsp), %r14    # D
    mov 48(%rsp), %r15    # G

    # Save callee-saved registers we will use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    # (r10, r11, rdx, rcx, r8, r9 still hold: A, B, nk, nl, nm, E)

    # Reserve stack space for our variables (must keep 16-byte alignment reasoning aside,
    # we don't call anything or use aligned stack SSE ops on this region)
    sub $96, %rsp
    # Layout:
    # 0(%rsp)  = F
    # 8(%rsp)  = C
    # 16(%rsp) = D
    # 24(%rsp) = G
    # 32(%rsp) = ni
    # 40(%rsp) = nj
    # 48(%rsp) = nk
    # 56(%rsp) = nl
    # 64(%rsp) = nm
    # 72(%rsp) = E
    # 80(%rsp) = A
    # 88(%rsp) = B

    mov %r12, 0(%rsp)     # F
    mov %r13, 8(%rsp)     # C
    mov %r14, 16(%rsp)    # D
    mov %r15, 24(%rsp)    # G

    mov %rdi, 32(%rsp)    # ni
    mov %rsi, 40(%rsp)    # nj
    mov %rdx, 48(%rsp)    # nk
    mov %rcx, 56(%rsp)    # nl
    mov %r8,  64(%rsp)    # nm
    mov %r9,  72(%rsp)    # E
    mov %r10, 80(%rsp)    # A
    mov %r11, 88(%rsp)    # B

    # ---------- Phase 1: E = A * B  (ni x nk) * (nk x nj) -> ni x nj ----------
    mov 32(%rsp), %r10   # ni
    mov 40(%rsp), %r11   # nj
    mov 48(%rsp), %rbx   # nk
    mov 72(%rsp), %r14   # E
    mov 80(%rsp), %r15   # A
    mov 88(%rsp), %rbp   # B

    xor %rax, %rax        # rax = i
.p1_i_loop:
    cmp %r10, %rax
    jge .p1_i_done
    xor %rcx, %rcx         # rcx = j
.p1_j_loop:
    cmp %r11, %rcx
    jge .p1_j_done

    vxorpd %xmm0, %xmm0, %xmm0

    mov %rax, %rdx
    imul %rbx, %rdx        # rdx = i*nk
    lea (%r15,%rdx,8), %r8 # r8 = &A[i*nk]

    xor %rsi, %rsi          # rsi = k
.p1_k_loop:
    cmp %rbx, %rsi
    jge .p1_k_done
    vmovsd (%r8,%rsi,8), %xmm1      # A[i*nk+k]
    mov %rsi, %r9
    imul %r11, %r9          # r9 = k*nj
    add %rcx, %r9            # r9 += j
    vmovsd (%rbp,%r9,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rsi
    jmp .p1_k_loop
.p1_k_done:
    mov %rax, %r9
    imul %r11, %r9
    add %rcx, %r9
    vmovsd %xmm0, (%r14,%r9,8)

    inc %rcx
    jmp .p1_j_loop
.p1_j_done:
    inc %rax
    jmp .p1_i_loop
.p1_i_done:

    # ---------- Phase 2: F = C * D  (nj x nm) * (nm x nl) -> nj x nl ----------
    mov 0(%rsp), %r14    # F
    mov 8(%rsp), %r15    # C
    mov 16(%rsp), %rbp   # D
    mov 40(%rsp), %r11   # nj
    mov 56(%rsp), %r12   # nl
    mov 64(%rsp), %r13   # nm

    xor %rax, %rax         # rax = p
.p2_i_loop:
    cmp %r11, %rax
    jge .p2_i_done
    xor %rcx, %rcx          # rcx = q
.p2_j_loop:
    cmp %r12, %rcx
    jge .p2_j_done

    vxorpd %xmm0, %xmm0, %xmm0

    mov %rax, %rdx
    imul %r13, %rdx          # rdx = p*nm
    lea (%r15,%rdx,8), %r8   # r8 = &C[p*nm]

    xor %rsi, %rsi            # rsi = k
.p2_k_loop:
    cmp %r13, %rsi
    jge .p2_k_done
    vmovsd (%r8,%rsi,8), %xmm1    # C[p*nm+k]
    mov %rsi, %r9
    imul %r12, %r9             # r9 = k*nl
    add %rcx, %r9               # r9 += q
    vmovsd (%rbp,%r9,8), %xmm2  # D[k*nl+q]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rsi
    jmp .p2_k_loop
.p2_k_done:
    mov %rax, %r9
    imul %r12, %r9
    add %rcx, %r9
    vmovsd %xmm0, (%r14,%r9,8)

    inc %rcx
    jmp .p2_j_loop
.p2_j_done:
    inc %rax
    jmp .p2_i_loop
.p2_i_done:

    # ---------- Phase 3: G = E * F  (ni x nj) * (nj x nl) -> ni x nl ----------
    mov 72(%rsp), %r15    # E
    mov 0(%rsp), %rbp     # F
    mov 24(%rsp), %r14    # G
    mov 32(%rsp), %r10    # ni
    mov 40(%rsp), %r11    # nj
    mov 56(%rsp), %r12    # nl

    xor %rax, %rax          # rax = i
.p3_i_loop:
    cmp %r10, %rax
    jge .p3_i_done
    xor %rcx, %rcx            # rcx = l
.p3_j_loop:
    cmp %r12, %rcx
    jge .p3_j_done

    vxorpd %xmm0, %xmm0, %xmm0

    mov %rax, %rdx
    imul %r11, %rdx           # rdx = i*nj
    lea (%r15,%rdx,8), %r8    # r8 = &E[i*nj]

    xor %rsi, %rsi              # rsi = k
.p3_k_loop:
    cmp %r11, %rsi
    jge .p3_k_done
    vmovsd (%r8,%rsi,8), %xmm1      # E[i*nj+k]
    mov %rsi, %r9
    imul %r12, %r9               # r9 = k*nl
    add %rcx, %r9                 # r9 += l
    vmovsd (%rbp,%r9,8), %xmm2    # F[k*nl+l]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rsi
    jmp .p3_k_loop
.p3_k_done:
    mov %rax, %r9
    imul %r12, %r9
    add %rcx, %r9
    vmovsd %xmm0, (%r14,%r9,8)

    inc %rcx
    jmp .p3_j_loop
.p3_j_done:
    inc %rax
    jmp .p3_i_loop
.p3_i_done:

    add $96, %rsp
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm3, .-mm3
