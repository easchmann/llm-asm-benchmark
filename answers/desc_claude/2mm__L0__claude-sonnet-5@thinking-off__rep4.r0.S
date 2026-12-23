# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# xmm0 = alpha
# xmm1 = beta
# rsp+8 = tmp   (after push)
# rsp+16 = A
# rsp+24 = B
# rsp+32 = C
# rsp+40 = D

.text
.globl mm2
.type mm2,@function
mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi      # save ni
    push %rsi      # save nj
    push %rdx      # save nk
    push %rcx      # save nl
    # stack layout after pushes (from rsp upward):
    # 0:  ni (saved)
    # 8:  nj (saved)
    # 16: nk (saved)
    # 24: nl (saved)
    # original stack args now at:
    # incoming args were at: 8(%rsp) before pushes started (before our 6 pushes+... )
    # We need to recompute original stack offsets.
    # At function entry, args 7-11 were at:
    #   8(%rsp)  = tmp
    #   16(%rsp) = A
    #   24(%rsp) = B
    #   32(%rsp) = C
    #   40(%rsp) = D
    # We did 6 pushes (rbp,rbx,r12,r13,r14,r15) = 48 bytes, then 4 more pushes = 32 bytes.
    # total extra = 80 bytes.
    movsd %xmm0, -8(%rsp)   # won't use, we'll store alpha/beta properly below
    sub $16, %rsp
    movsd %xmm0, 0(%rsp)    # alpha
    movsd %xmm1, 8(%rsp)    # beta

    # Now stack offsets:
    # 0(%rsp) = alpha
    # 8(%rsp) = beta
    # 16(%rsp) = ni (saved)
    # 24(%rsp) = nj (saved)
    # 32(%rsp) = nk (saved)
    # 40(%rsp) = nl (saved)
    # original incoming stack args (tmp,A,B,C,D) were at 8,16,24,32,40 before our pushes.
    # total pushes before the sub: 6 regs (48) + 4 regs (32) = 80, then sub 16 => 96.
    # original arg at offset X (from entry rsp+X, X=8,16,24,32,40) is now at rsp + 96 + X
    mov 96+8(%rsp), %r8    # tmp
    mov 96+16(%rsp), %r9   # A
    mov 96+24(%rsp), %r10  # B
    mov 96+32(%rsp), %r11  # C
    mov 96+40(%rsp), %rax  # D

    mov 16(%rsp), %rdi   # ni
    mov 24(%rsp), %rsi   # nj
    mov 32(%rsp), %rdx   # nk
    mov 40(%rsp), %rcx   # nl

    # registers for pointers: r8=tmp, r9=A, r10=B, r11=C, rax=D
    # save D pointer somewhere safe since rax gets used; use r12
    mov %rax, %r12       # D base

    # ---- First loop nest: compute tmp ----
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     tmp[i*nj+j] = 0
    #     for k in 0..nk-1:
    #       tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
    #
    # Use r13 = i, r14 = j, r15 = k
    movsd 0(%rsp), %xmm8    # alpha kept in xmm8

    xor %r13, %r13          # i = 0
.Louter1:
    cmp %rdi, %r13
    jge .Ldone1

    # rowA = A + i*nk
    mov %r13, %rax
    imul %rdx, %rax         # i*nk
    lea (%r9,%rax,8), %r14  # r14 = &A[i*nk]   (use as rowA pointer, careful: reuse r14 later for j? pick new reg)
    # rowTmp = tmp + i*nj
    mov %r13, %rbx
    imul %rsi, %rbx          # i*nj
    lea (%r8,%rbx,8), %rbx   # rbx = &tmp[i*nj]

    xor %r15, %r15           # j = 0
.Linner_j1:
    cmp %rsi, %r15
    jge .Lend_j1

    vxorpd %xmm0, %xmm0, %xmm0   # acc = 0

    xor %rcx, %rcx          # k = 0 (nl not needed again until later; nl saved on stack)
.Linner_k1:
    cmp %rdx, %rcx
    jge .Lend_k1

    # A[i*nk + k] = *(rowA + k)
    vmovsd (%r14,%rcx,8), %xmm1
    vmulsd %xmm8, %xmm1, %xmm1       # alpha * A[i,k]

    # B[k*nj + j]
    mov %rcx, %rax
    imul %rsi, %rax          # k*nj
    add %r15, %rax           # + j
    vmovsd (%r10,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %rcx
    jmp .Linner_k1
.Lend_k1:
    vmovsd %xmm0, (%rbx,%r15,8)

    inc %r15
    jmp .Linner_j1
.Lend_j1:

    inc %r13
    jmp .Louter1
.Ldone1:

    # reload nl into rcx (it was clobbered)
    mov 40(%rsp), %rcx

    # ---- Second loop nest: update D ----
    # for i in 0..ni-1:
    #   for j in 0..nl-1:
    #     D[i*nl+j] *= beta
    #     for k in 0..nj-1:
    #       D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    movsd 8(%rsp), %xmm9     # beta

    xor %r13, %r13           # i = 0
.Louter2:
    cmp %rdi, %r13
    jge .Ldone2

    # rowTmp = tmp + i*nj
    mov %r13, %rax
    imul %rsi, %rax
    lea (%r8,%rax,8), %r14   # r14 = &tmp[i*nj]

    # rowD = D + i*nl
    mov %r13, %rbx
    imul %rcx, %rbx
    lea (%r12,%rbx,8), %rbx  # rbx = &D[i*nl]

    xor %r15, %r15           # j = 0
.Linner_j2:
    cmp %rcx, %r15
    jge .Lend_j2

    vmovsd (%rbx,%r15,8), %xmm0
    vmulsd %xmm9, %xmm0, %xmm0     # D[i,j] *= beta

    xor %rax, %rax          # k = 0 (reuse rax; careful, rax used for pointers elsewhere? none active now)
.Linner_k2:
    cmp %rsi, %rax
    jge .Lend_k2

    vmovsd (%r14,%rax,8), %xmm1   # tmp[i*nj+k]

    # C[k*nl + j]
    push %rax
    mov %rax, %rax          # no-op
    imul %rcx, %rax         # wrong: need k*nl, rax already holds k; use separate reg
    pop %rax
    # Let's compute properly below instead.
    jmp .Lcompute_C2
.Lcompute_C2:
    mov %rax, %rdx           # tmp copy of k (careful: rdx held nk earlier, not needed anymore)
    imul %rcx, %rdx          # k*nl
    add %r15, %rdx           # + j
    vmovsd (%r11,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    inc %rax
    jmp .Linner_k2
.Lend_k2:
    vmovsd %xmm0, (%rbx,%r15,8)

    inc %r15
    jmp .Linner_j2
.Lend_j2:

    inc %r13
    jmp .Louter2
.Ldone2:

    add $16, %rsp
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
.size mm2,.-mm2
