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
    sub     $64, %rsp      # scratch area for saved args, keep 16-byte alignment (6 pushes=48, +64=112, orig rsp was 16-aligned before call; after push ret addr it's 8 mod 16, so total offset must keep things consistent - we just need any sufficient space; correctness of alignment matters only for calls, which we don't make)

    # Save all incoming arguments into our scratch stack area (just below saved regs)
    # Layout at [rsp + 0..88), we use offsets 0,8,16,...
    mov     %rdi, 0(%rsp)    # ni
    mov     %rsi, 8(%rsp)    # nj
    mov     %rdx, 16(%rsp)   # nk
    mov     %rcx, 24(%rsp)   # nl
    mov     %r8,  32(%rsp)   # nm
    mov     %r9,  40(%rsp)   # E

    # original stack args (before our pushes/sub) were at:
    # ret_addr, then A,B,F,C,D,G at 8,16,24,32,40,48 relative to rsp at function entry.
    # We pushed 6 regs (48 bytes) then subtracted 64 => total 112 bytes added to rsp.
    mov     112+8(%rsp), %rax
    mov     %rax, 48(%rsp)   # A
    mov     112+16(%rsp), %rax
    mov     %rax, 56(%rsp)   # B
    mov     112+24(%rsp), %rax
    mov     %rax, 64(%rsp)   # F
    mov     112+32(%rsp), %rax
    mov     %rax, 72(%rsp)   # C
    mov     112+40(%rsp), %rax
    mov     %rax, 80(%rsp)   # D
    mov     112+48(%rsp), %rax
    mov     %rax, 88(%rsp)   # G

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
    mov     80(%rsp), %r9    # D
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
    mov     88(%rsp), %r10   # G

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

    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm3, .-mm3
