# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# E = A * B   (ni x nk) * (nk x nj) -> ni x nj
# F = C * D   (nj x nm) * (nm x nl) -> nj x nl
# G = E * F   (ni x nj) * (nj x nl) -> ni x nl

.globl mm3
.text
.type mm3,@function

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # After 6 pushes, rsp is 16-byte aligned (since it was 16-aligned at call,
    # then ret addr pushed -> 8 mod 16, then 6 pushes -> 8+48=56 => 8 mod16... )
    # We don't call anything, so alignment doesn't matter for correctness here.
    sub     $80, %rsp      # scratch area

    # At function entry (before our 6 pushes), the stack had:
    #   [rsp_entry+0]  = return address
    #   [rsp_entry+8]  = A
    #   [rsp_entry+16] = B
    #   [rsp_entry+24] = F
    #   [rsp_entry+32] = C
    #   [rsp_entry+40] = D
    #   [rsp_entry+48] = G
    # We pushed 6 registers (48 bytes) then subtracted 80.
    # So current rsp = rsp_entry - 48 - 80 = rsp_entry - 128.
    # Thus rsp_entry = rsp + 128, and the stack args are at:
    #   A: rsp+128+8  = rsp+136
    #   B: rsp+128+16 = rsp+144
    #   F: rsp+128+24 = rsp+152
    #   C: rsp+128+32 = rsp+160
    #   D: rsp+128+40 = rsp+168
    #   G: rsp+128+48 = rsp+176

    mov     %rdi, 0(%rsp)    # ni
    mov     %rsi, 8(%rsp)    # nj
    mov     %rdx, 16(%rsp)   # nk
    mov     %rcx, 24(%rsp)   # nl
    mov     %r8,  32(%rsp)   # nm
    mov     %r9,  40(%rsp)   # E

    mov     136(%rsp), %rax
    mov     %rax, 48(%rsp)   # A
    mov     144(%rsp), %rax
    mov     %rax, 56(%rsp)   # B
    mov     152(%rsp), %rax
    mov     %rax, 64(%rsp)   # F
    mov     160(%rsp), %rax
    mov     %rax, 72(%rsp)   # C
    mov     168(%rsp), %rax
    mov     %rax, 88(%rsp)   # D   (note: we need more room; use separate slot)
    mov     176(%rsp), %rax
    mov     %rax, 96(%rsp)   # G

    # ---------------- Phase 1: E = A * B ----------------
    # dims: ni x nk times nk x nj -> ni x nj
    mov     0(%rsp), %r12    # ni
    mov     8(%rsp), %r13    # nj
    mov     16(%rsp), %r14   # nk
    mov     48(%rsp), %r8    # A
    mov     56(%rsp), %r9    # B
    mov     40(%rsp), %r10   # E

    xor     %rbx, %rbx       # i = 0
.p1_i:
    cmp     %r12, %rbx
    jge     .p1_i_end
    xor     %rbp, %rbp       # j = 0
.p1_j:
    cmp     %r13, %rbp
    jge     .p1_j_end
    vxorpd  %xmm0, %xmm0, %xmm0  # sum
    xor     %r15, %r15       # k = 0
.p1_k:
    cmp     %r14, %r15
    jge     .p1_k_end
    # A[i*nk + k]
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %r15, %rax
    vmovsd  (%r8,%rax,8), %xmm1
    # B[k*nj + j]
    mov     %r15, %rax
    imul    %r13, %rax
    add     %rbp, %rax
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r15
    jmp     .p1_k
.p1_k_end:
    # E[i*nj + j] = sum
    mov     %rbx, %rax
    imul    %r13, %rax
    add     %rbp, %rax
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rbp
    jmp     .p1_j
.p1_j_end:
    inc     %rbx
    jmp     .p1_i
.p1_i_end:

    # ---------------- Phase 2: F = C * D ----------------
    # dims: nj x nm times nm x nl -> nj x nl
    mov     8(%rsp), %r12    # nj
    mov     32(%rsp), %r13   # nm
    mov     24(%rsp), %r14   # nl
    mov     72(%rsp), %r8    # C
    mov     88(%rsp), %r9    # D
    mov     64(%rsp), %r10   # F

    xor     %rbx, %rbx       # i = 0 (row in C / F), range nj
.p2_i:
    cmp     %r12, %rbx
    jge     .p2_i_end
    xor     %rbp, %rbp       # j = 0 (col in D / F), range nl
.p2_j:
    cmp     %r14, %rbp
    jge     .p2_j_end
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r15, %r15       # k = 0, range nm
.p2_k:
    cmp     %r13, %r15
    jge     .p2_k_end
    # C[i*nm + k]
    mov     %rbx, %rax
    imul    %r13, %rax
    add     %r15, %rax
    vmovsd  (%r8,%rax,8), %xmm1
    # D[k*nl + j]
    mov     %r15, %rax
    imul    %r14, %rax
    add     %rbp, %rax
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r15
    jmp     .p2_k
.p2_k_end:
    # F[i*nl + j] = sum
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %rbp, %rax
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rbp
    jmp     .p2_j
.p2_j_end:
    inc     %rbx
    jmp     .p2_i
.p2_i_end:

    # ---------------- Phase 3: G = E * F ----------------
    # dims: ni x nj times nj x nl -> ni x nl
    mov     0(%rsp), %r12    # ni
    mov     8(%rsp), %r13    # nj
    mov     24(%rsp), %r14   # nl
    mov     40(%rsp), %r8    # E
    mov     64(%rsp), %r9    # F
    mov     96(%rsp), %r10   # G

    xor     %rbx, %rbx       # i = 0, range ni
.p3_i:
    cmp     %r12, %rbx
    jge     .p3_i_end
    xor     %rbp, %rbp       # j = 0, range nl
.p3_j:
    cmp     %r14, %rbp
    jge     .p3_j_end
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %r15, %r15       # k = 0, range nj
.p3_k:
    cmp     %r13, %r15
    jge     .p3_k_end
    # E[i*nj + k]
    mov     %rbx, %rax
    imul    %r13, %rax
    add     %r15, %rax
    vmovsd  (%r8,%rax,8), %xmm1
    # F[k*nl + j]
    mov     %r15, %rax
    imul    %r14, %rax
    add     %rbp, %rax
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r15
    jmp     .p3_k
.p3_k_end:
    # G[i*nl + j] = sum
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %rbp, %rax
    vmovsd  %xmm0, (%r10,%rax,8)
    inc     %rbp
    jmp     .p3_j
.p3_j_end:
    inc     %rbx
    jmp     .p3_i
.p3_i_end:

    add     $80, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm3, .-mm3
