# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Arguments (SysV):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   [rsp+8]  = A   (first stack arg after return addr)
#   [rsp+16] = B
#   [rsp+24] = F
#   [rsp+32] = C
#   [rsp+40] = D
#   [rsp+48] = G
#
# Computes:
#   E = A * B   (ni x nj = (ni x nk) * (nk x nj))
#   F = C * D   (nj x nl = (nj x nm) * (nm x nl))
#   G = E * F   (ni x nl = (ni x nj) * (nj x nl))

.globl mm3
.text
.align 16
mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi   # save ni
    push %rsi   # save nj
    push %rdx   # save nk
    push %rcx   # save nl
    push %r8    # save nm
    push %r9    # save E

    # Stack layout now (after 12 pushes = 96 bytes, plus original return addr):
    # original stack args were at [rsp_orig+8..+48] before our pushes.
    # We pushed 6 regs (48 bytes) on top of the 6 earlier pushes (48 bytes) = 96 bytes total.
    # So original [rsp_orig+N] is now at [rsp+96+N].

    movq 96+8(%rsp), %rax   # A
    movq %rax, 8(%rsp)      # save A at [rsp+8] overwrite area? NO - need dedicated slots.

    # Let's instead allocate fixed local storage for all pointers/sizes.
    jmp .Lsetup

.Lsetup:
    # Pop back what we pushed; redo properly with a clean frame.
    pop %r9
    pop %r8
    pop %rcx
    pop %rdx
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp

    # Now re-enter with a proper frame using locals on stack.
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp
    # Layout of locals (relative to rsp):
    # 0:  ni
    # 8:  nj
    # 16: nk
    # 24: nl
    # 32: nm
    # 40: E
    # 48: A
    # 56: B
    # 64: F
    # 72: C
    # 80: D
    # 88: G

    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8, 32(%rsp)
    movq %r9, 40(%rsp)

    # stack args: after prologue, original caller stack args are at
    # [rbp + 16 + 0*8] = A, +8 = B, +16 = F, +24 = C, +32 = D, +40 = G
    # because: rbp points to saved rbp; return addr at [rbp+8]; args start at [rbp+16]
    movq 16(%rbp), %rax
    movq %rax, 48(%rsp)   # A
    movq 24(%rbp), %rax
    movq %rax, 56(%rsp)   # B
    movq 32(%rbp), %rax
    movq %rax, 64(%rsp)   # F
    movq 40(%rbp), %rax
    movq %rax, 72(%rsp)   # C
    movq 48(%rbp), %rax
    movq %rax, 80(%rsp)   # D
    movq 56(%rbp), %rax
    movq %rax, 88(%rsp)   # G

    # ---------- Compute E = A * B ----------
    # ni x nk times nk x nj -> ni x nj
    movq 0(%rsp), %r10      # ni
    movq 8(%rsp), %r11      # nj
    movq 16(%rsp), %r12     # nk
    movq 48(%rsp), %r13     # A
    movq 56(%rsp), %r14     # B
    movq 40(%rsp), %r15     # E

    xor %rbx, %rbx          # i = 0
.Lmm1_i:
    cmp %r10, %rbx
    jge .Lmm1_done
    xor %rcx, %rcx          # j = 0
.Lmm1_j:
    cmp %r11, %rcx
    jge .Lmm1_j_done
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    xor %rdx, %rdx          # k = 0
.Lmm1_k:
    cmp %r12, %rdx
    jge .Lmm1_k_done
    # A[i*nk + k]
    mov %rbx, %rax
    imul %r12, %rax
    add %rdx, %rax
    movsd (%r13,%rax,8), %xmm1
    # B[k*nj + j]
    mov %rdx, %rax
    imul %r11, %rax
    add %rcx, %rax
    movsd (%r14,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .Lmm1_k
.Lmm1_k_done:
    mov %rbx, %rax
    imul %r11, %rax
    add %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)
    inc %rcx
    jmp .Lmm1_j
.Lmm1_j_done:
    inc %rbx
    jmp .Lmm1_i
.Lmm1_done:

    # ---------- Compute F = C * D ----------
    # nj x nm times nm x nl -> nj x nl
    movq 8(%rsp), %r10       # nj
    movq 24(%rsp), %r11      # nl
    movq 32(%rsp), %r12      # nm
    movq 72(%rsp), %r13      # C
    movq 80(%rsp), %r14      # D
    movq 64(%rsp), %r15      # F

    xor %rbx, %rbx           # i = 0
.Lmm2_i:
    cmp %r10, %rbx
    jge .Lmm2_done
    xor %rcx, %rcx           # j = 0
.Lmm2_j:
    cmp %r11, %rcx
    jge .Lmm2_j_done
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rdx, %rdx
.Lmm2_k:
    cmp %r12, %rdx
    jge .Lmm2_k_done
    mov %rbx, %rax
    imul %r12, %rax
    add %rdx, %rax
    movsd (%r13,%rax,8), %xmm1
    mov %rdx, %rax
    imul %r11, %rax
    add %rcx, %rax
    movsd (%r14,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .Lmm2_k
.Lmm2_k_done:
    mov %rbx, %rax
    imul %r11, %rax
    add %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)
    inc %rcx
    jmp .Lmm2_j
.Lmm2_j_done:
    inc %rbx
    jmp .Lmm2_i
.Lmm2_done:

    # ---------- Compute G = E * F ----------
    # ni x nj times nj x nl -> ni x nl
    movq 0(%rsp), %r10        # ni
    movq 24(%rsp), %r11       # nl
    movq 8(%rsp), %r12        # nj
    movq 40(%rsp), %r13       # E
    movq 64(%rsp), %r14       # F
    movq 88(%rsp), %r15       # G

    xor %rbx, %rbx            # i = 0
.Lmm3_i:
    cmp %r10, %rbx
    jge .Lmm3_done
    xor %rcx, %rcx            # j = 0
.Lmm3_j:
    cmp %r11, %rcx
    jge .Lmm3_j_done
    vxorpd %xmm0, %xmm0, %xmm0
    xor %rdx, %rdx
.Lmm3_k:
    cmp %r12, %rdx
    jge .Lmm3_k_done
    mov %rbx, %rax
    imul %r12, %rax
    add %rdx, %rax
    movsd (%r13,%rax,8), %xmm1
    mov %rdx, %rax
    imul %r11, %rax
    add %rcx, %rax
    movsd (%r14,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp .Lmm3_k
.Lmm3_k_done:
    mov %rbx, %rax
    imul %r11, %rax
    add %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)
    inc %rcx
    jmp .Lmm3_j
.Lmm3_j_done:
    inc %rbx
    jmp .Lmm3_i
.Lmm3_done:

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
