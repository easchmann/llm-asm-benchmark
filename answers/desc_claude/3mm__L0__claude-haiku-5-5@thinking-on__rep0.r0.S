# mm3: G = (A*B) * (C*D), computed as E = A*B, F = C*D, G = E*F.
# x86-64 GNU as, AT&T syntax, System V ABI. Scalar SSE2 only, no calls.
#
# Stack frame after prologue (rsp-relative):
#   0 ni, 8 nj, 16 nk, 24 nl, 32 nm, 40 E, 48 A, 56 B, 64 F, 72 C, 80 D, 88 G

    .text
    .globl mm3
    .type  mm3, @function

mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $96, %rsp

    # Save integer and pointer arguments into the local frame.
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8,  32(%rsp)     # nm
    movq %r9,  40(%rsp)     # E

    # Stack arguments 7..12 sit at 152..192(%rsp) after the frame setup.
    movq 152(%rsp), %rax
    movq %rax, 48(%rsp)     # A
    movq 160(%rsp), %rax
    movq %rax, 56(%rsp)     # B
    movq 168(%rsp), %rax
    movq %rax, 64(%rsp)     # F
    movq 176(%rsp), %rax
    movq %rax, 72(%rsp)     # C
    movq 184(%rsp), %rax
    movq %rax, 80(%rsp)     # D
    movq 192(%rsp), %rax
    movq %rax, 88(%rsp)     # G

    # ---------------------------------------------------------------
    # Phase 1: E[i*nj+j] = sum_k A[i*nk+k] * B[k*nj+j]
    # ---------------------------------------------------------------
    xorq %r13, %r13                 # i = 0
p1_i:
    cmpq 0(%rsp), %r13              # i < ni ?
    jge  p1_done
    movq %r13, %r10
    imulq 16(%rsp), %r10            # i*nk
    shlq $3, %r10
    addq 48(%rsp), %r10             # r10 = &A[i*nk]
    movq 8(%rsp), %r15
    shlq $3, %r15                   # r15 = nj*8 (B row stride)
    xorq %r14, %r14                 # j = 0
p1_j:
    cmpq 8(%rsp), %r14              # j < nj ?
    jge  p1_jend
    movq 56(%rsp), %rdx
    leaq (%rdx,%r14,8), %rdx        # rdx = &B[j]
    movq %r10, %rax                 # rax = &A[i*nk]
    movq 16(%rsp), %r12             # k count = nk
    xorpd %xmm0, %xmm0
p1_k:
    testq %r12, %r12
    jz   p1_kend
    movsd (%rax), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq %r15, %rdx
    decq %r12
    jmp  p1_k
p1_kend:
    movq %r13, %rdi
    imulq 8(%rsp), %rdi             # i*nj
    addq %r14, %rdi                 # i*nj + j
    movq 40(%rsp), %rsi
    movsd %xmm0, (%rsi,%rdi,8)      # E[...] = acc
    incq %r14
    jmp  p1_j
p1_jend:
    incq %r13
    jmp  p1_i
p1_done:

    # ---------------------------------------------------------------
    # Phase 2: F[i*nl+j] = sum_k C[i*nm+k] * D[k*nl+j]
    #          for i < nj, j < nl, k < nm
    # ---------------------------------------------------------------
    xorq %r13, %r13
p2_i:
    cmpq 8(%rsp), %r13              # i < nj ?
    jge  p2_done
    movq %r13, %r10
    imulq 32(%rsp), %r10            # i*nm
    shlq $3, %r10
    addq 72(%rsp), %r10             # r10 = &C[i*nm]
    movq 24(%rsp), %r15
    shlq $3, %r15                   # r15 = nl*8 (D row stride)
    xorq %r14, %r14
p2_j:
    cmpq 24(%rsp), %r14             # j < nl ?
    jge  p2_jend
    movq 80(%rsp), %rdx
    leaq (%rdx,%r14,8), %rdx        # rdx = &D[j]
    movq %r10, %rax
    movq 32(%rsp), %r12             # k count = nm
    xorpd %xmm0, %xmm0
p2_k:
    testq %r12, %r12
    jz   p2_kend
    movsd (%rax), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq %r15, %rdx
    decq %r12
    jmp  p2_k
p2_kend:
    movq %r13, %rdi
    imulq 24(%rsp), %rdi            # i*nl
    addq %r14, %rdi
    movq 64(%rsp), %rsi
    movsd %xmm0, (%rsi,%rdi,8)      # F[...] = acc
    incq %r14
    jmp  p2_j
p2_jend:
    incq %r13
    jmp  p2_i
p2_done:

    # ---------------------------------------------------------------
    # Phase 3: G[i*nl+j] = sum_k E[i*nj+k] * F[k*nl+j]
    #          for i < ni, j < nl, k < nj
    # ---------------------------------------------------------------
    xorq %r13, %r13
p3_i:
    cmpq 0(%rsp), %r13              # i < ni ?
    jge  p3_done
    movq %r13, %r10
    imulq 8(%rsp), %r10             # i*nj
    shlq $3, %r10
    addq 40(%rsp), %r10             # r10 = &E[i*nj]
    movq 24(%rsp), %r15
    shlq $3, %r15                   # r15 = nl*8 (F row stride)
    xorq %r14, %r14
p3_j:
    cmpq 24(%rsp), %r14             # j < nl ?
    jge  p3_jend
    movq 64(%rsp), %rdx
    leaq (%rdx,%r14,8), %rdx        # rdx = &F[j]
    movq %r10, %rax
    movq 8(%rsp), %r12              # k count = nj
    xorpd %xmm0, %xmm0
p3_k:
    testq %r12, %r12
    jz   p3_kend
    movsd (%rax), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    addq %r15, %rdx
    decq %r12
    jmp  p3_k
p3_kend:
    movq %r13, %rdi
    imulq 24(%rsp), %rdi            # i*nl
    addq %r14, %rdi
    movq 88(%rsp), %rsi
    movsd %xmm0, (%rsi,%rdi,8)      # G[...] = acc
    incq %r14
    jmp  p3_j
p3_jend:
    incq %r13
    jmp  p3_i
p3_done:

    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
