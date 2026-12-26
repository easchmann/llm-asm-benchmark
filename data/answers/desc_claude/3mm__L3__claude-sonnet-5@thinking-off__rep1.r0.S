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
#  [rsp+8]  = A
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
    push %rdi      # save ni
    push %rsi      # save nj
    push %rdx      # save nk
    push %rcx      # save nl
    push %r8       # save nm
    push %r9       # save E
    # rbp+16 ... are the original incoming stack args (relative to original rbp)
    # original stack right after `push %rbp; mov %rsp,%rbp` : rbp points to saved old rbp,
    # return address at rbp+8, first stack arg (A) at rbp+16.
    mov 16(%rbp), %r10   # A
    mov 24(%rbp), %r11   # B
    mov 32(%rbp), %r14   # F
    mov 40(%rbp), %r15   # C
    mov 48(%rbp), %rbx   # D
    mov 56(%rbp), %r12   # G

    # Save these pointers to stack too (we'll need many regs); use dedicated stack slots.
    sub $64, %rsp
    mov %r10, 0(%rsp)    # A
    mov %r11, 8(%rsp)    # B
    mov %r14, 16(%rsp)   # F
    mov %r15, 24(%rsp)   # C
    mov %rbx, 32(%rsp)   # D
    mov %r12, 40(%rsp)   # G

    # restore scalar args from earlier pushes (they are at known offsets below rbp,
    # but simplest: re-load from original registers area we pushed: layout from rbp:
    # rbp-8  = rbx(saved)
    # rbp-16 = r12
    # rbp-24 = r13
    # rbp-32 = r14
    # rbp-40 = r15
    # rbp-48 = ni
    # rbp-56 = nj
    # rbp-64 = nk
    # rbp-72 = nl
    # rbp-80 = nm
    # rbp-88 = E
    mov -48(%rbp), %rdi   # ni
    mov -56(%rbp), %rsi   # nj
    mov -64(%rbp), %rdx   # nk
    mov -72(%rbp), %rcx   # nl
    mov -80(%rbp), %r8    # nm
    mov -88(%rbp), %r9    # E

    # Save ni,nj,nk,nl,nm,E into our stack block too for easy reuse (extend block)
    sub $48, %rsp
    mov %rdi, 0(%rsp)    # ni
    mov %rsi, 8(%rsp)    # nj
    mov %rdx, 16(%rsp)   # nk
    mov %rcx, 24(%rsp)   # nl
    mov %r8,  32(%rsp)   # nm
    mov %r9,  40(%rsp)   # E

    # Now the earlier 64-byte block (A,B,F,C,D,G) is at offsets +48.. from new rsp
    # Let's define constant offsets:
    #   48(%rsp) = A
    #   56(%rsp) = B
    #   64(%rsp) = F
    #   72(%rsp) = C
    #   80(%rsp) = D
    #   88(%rsp) = G
    #
    #   0(%rsp)  = ni
    #   8(%rsp)  = nj
    #   16(%rsp) = nk
    #   24(%rsp) = nl
    #   32(%rsp) = nm
    #   40(%rsp) = E

    # -----------------------------
    # Step 1: E = A * B  (ni x nk) * (nk x nj) -> ni x nj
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

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator (4 doubles)
    xor %r15, %r15               # k = 0

    # compute row base for A: i*nk
    mov %r13, %rax
    imul %rdx, %rax
    mov %rax, %r8          # a_row_base (index) = i*nk

    mov %r14, %r9           # j (index for B column)

.L1_k_vec:
    mov %rdx, %rcx
    sub %r15, %rcx
    cmp $4, %rcx
    jl .L1_k_scalar

    # load A[i, k..k+3] contiguous: A + (a_row_base + k)*8
    lea (%r8, %r15), %rax
    lea (%r10, %rax, 8), %rax
    vmovupd (%rax), %ymm1        # A[i,k..k+3]

    # load B[k..k+3, j] strided by nj (not contiguous) -> gather manually
    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm2
    add %rsi, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm3
    vunpcklpd %xmm3, %xmm2, %xmm2
    mov %r15, %rax
    add $2, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm4
    mov %r15, %rax
    add $3, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm5
    vunpcklpd %xmm5, %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm2, %ymm2

    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    add $4, %r15
    jmp .L1_k_vec

.L1_k_scalar:
    cmp %rdx, %r15
    jge .L1_k_reduce

    mov %r8, %rax
    add %r15, %rax
    lea (%r10, %rax, 8), %rax
    vmovsd (%rax), %xmm1

    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rax
    vmovsd (%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm0, %xmm3
    vaddsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, %xmm0, %xmm0

    inc %r15
    jmp .L1_k_scalar

.L1_k_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm0, %xmm6   # final sum in xmm6 low

    # store E[i,j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    lea (%r12, %rax, 8), %rax
    vmovsd %xmm6, (%rax)

    inc %r14
    jmp .L1_j

.L1_i_next:
    inc %r13
    jmp .L1_i

.L1_done:

    # -----------------------------
    # Step 2: F = C * D  (nj x nm) * (nm x nl) -> nj x nl
    # -----------------------------
    mov 8(%rsp), %rdi     # nj
    mov 24(%rsp), %rsi    # nl
    mov 32(%rsp), %rdx    # nm
    mov 72(%rsp), %r10    # C
    mov 80(%rsp), %r11    # D
    mov 64(%rsp), %r12    # F (output)

    xor %r13, %r13        # i = 0
.L2_i:
    cmp %rdi, %r13
    jge .L2_done

    xor %r14, %r14        # j = 0
.L2_j:
    cmp %rsi, %r14
    jge .L2_i_next

    vxorpd %ymm0, %ymm0, %ymm0
    xor %r15, %r15

    mov %r13, %rax
    imul %rdx, %rax
    mov %rax, %r8          # c_row_base = i*nm

    mov %r14, %r9           # j (for D column)

.L2_k_vec:
    mov %rdx, %rcx
    sub %r15, %rcx
    cmp $4, %rcx
    jl .L2_k_scalar

    lea (%r8, %r15), %rax
    lea (%r10, %rax, 8), %rax
    vmovupd (%rax), %ymm1

    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm2
    add %rsi, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm3
    vunpcklpd %xmm3, %xmm2, %xmm2
    mov %r15, %rax
    add $2, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm4
    mov %r15, %rax
    add $3, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm5
    vunpcklpd %xmm5, %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm2, %ymm2

    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    add $4, %r15
    jmp .L2_k_vec

.L2_k_scalar:
    cmp %rdx, %r15
    jge .L2_k_reduce

    mov %r8, %rax
    add %r15, %rax
    lea (%r10, %rax, 8), %rax
    vmovsd (%rax), %xmm1

    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rax
    vmovsd (%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm0, %xmm3
    vaddsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, %xmm0, %xmm0

    inc %r15
    jmp .L2_k_scalar

.L2_k_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm0, %xmm6

    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    lea (%r12, %rax, 8), %rax
    vmovsd %xmm6, (%rax)

    inc %r14
    jmp .L2_j

.L2_i_next:
    inc %r13
    jmp .L2_i

.L2_done:

    # -----------------------------
    # Step 3: G = E * F  (ni x nj) * (nj x nl) -> ni x nl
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

    vxorpd %ymm0, %ymm0, %ymm0
    xor %r15, %r15

    mov %r13, %rax
    imul %rdx, %rax
    mov %rax, %r8          # e_row_base = i*nj

    mov %r14, %r9           # l index (for F column)

.L3_k_vec:
    mov %rdx, %rcx
    sub %r15, %rcx
    cmp $4, %rcx
    jl .L3_k_scalar

    lea (%r8, %r15), %rax
    lea (%r10, %rax, 8), %rax
    vmovupd (%rax), %ymm1

    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm2
    add %rsi, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm3
    vunpcklpd %xmm3, %xmm2, %xmm2
    mov %r15, %rax
    add $2, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm4
    mov %r15, %rax
    add $3, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rbx
    vmovsd (%rbx), %xmm5
    vunpcklpd %xmm5, %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm2, %ymm2

    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    add $4, %r15
    jmp .L3_k_vec

.L3_k_scalar:
    cmp %rdx, %r15
    jge .L3_k_reduce

    mov %r8, %rax
    add %r15, %rax
    lea (%r10, %rax, 8), %rax
    vmovsd (%rax), %xmm1

    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    lea (%r11, %rax, 8), %rax
    vmovsd (%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm0, %xmm3
    vaddsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, %xmm0, %xmm0

    inc %r15
    jmp .L3_k_scalar

.L3_k_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm0, %xmm6

    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    lea (%r12, %rax, 8), %rax
    vmovsd %xmm6, (%rax)

    inc %r14
    jmp .L3_j

.L3_i_next:
    inc %r13
    jmp .L3_i

.L3_done:

    add $112, %rsp   # pop the two stack blocks (64+48)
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
    ret

.size mm3, .-mm3
