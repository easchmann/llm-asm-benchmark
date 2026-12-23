    .globl mm2
    .text

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V calling convention for x86-64:
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = alpha, r9 = beta,
# [rsp+8] = tmp, [rsp+16] = A, [rsp+24] = B, [rsp+32] = C, [rsp+40] = D

mm2:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Now stack layout (from new %rsp):
    # +0:  rdi  (ni)
    # +8:  rsi  (nj)
    # +16: rdx  (nk)
    # +24: rcx  (nl)
    # +32: r8   (alpha)
    # +40: r9   (beta)
    # +48: r10  (tmp)
    # +56: r11  (A)
    # +64: r12  (B)
    # +72: r13  (C)
    # +80: r14  (D)
    # We'll use scratch area starting at +88

    # Save scalar arguments
    movq    8(%rsp),  %r10    # r10 = ni
    movq    16(%rsp), %r11    # r11 = nj
    movq    24(%rsp), %r12    # r12 = nk
    movq    32(%rsp), %r13    # r13 = nl

    # Save alpha and beta to stack for later use
    # alpha was in r8, beta in r9, but they've been pushed
    # Let me reload from the saved values
    # Actually, let me just use the original registers before push
    # Let me restructure

    # Let me start over with a cleaner approach

# Let me redo this properly.

    # First, let me save all the needed values
    # We pushed rbp, r15, r14, r13, r12, rbx, r11, r10, r9, r8, rcx, rdx, rsi, rdi
    # So the original arguments are on the stack now.

    # Let me use different register assignments to avoid confusion.
    # I'll save everything and work from there.

    # Original arguments (now on stack):
    # %rsp+0:  rbp
    # %rsp+8:  r15
    # %rsp+16: r14
    # %rsp+24: r13
    # %rsp+32: r12
    # %rsp+40: rbx
    # %rsp+48: r11
    # %rsp+56: r10
    # %rsp+64: r9  (beta)
    # %rsp+72: r8  (alpha)
    # %rsp+80: rcx (nl)
    # %rsp+88: rdx (nk)
    # %rsp+96: rsi (nj)
    # %rsp+104: rdi (ni)
    # %rsp+112: tmp
    # %rsp+120: A
    # %rsp+128: B
    # %rsp+136: C
    # %rsp+144: D

    movq    104(%rsp), %rax   # rax = ni
    movq    96(%rsp),  %rbx   # rbx = nj
    movq    88(%rsp),  %rcx   # rcx = nk
    movq    80(%rsp),  %rdx   # rdx = nl

    # Save alpha and beta
    # alpha is in the saved r8 at %rsp+72
    # beta is in the saved r9 at %rsp+64
    movsd   72(%rsp), %xmm0   # xmm0 = alpha
    movsd   64(%rsp), %xmm1   # xmm1 = beta

    # Save alpha and beta to stack for persistent use
    movsd   %xmm0, 152(%rsp)  # alpha
    movsd   %xmm1, 160(%rsp)  # beta

    # Load pointers
    movq    112(%rsp), %r10   # r10 = tmp
    movq    120(%rsp), %r11   # r11 = A
    movq    128(%rsp), %r12   # r12 = B
    movq    136(%rsp), %r13   # r13 = C
    movq    144(%rsp), %r14   # r14 = D

    # Now: rax=ni, rbx=nj, rcx=nk, rdx=nl
    # r10=tmp, r11=A, r12=B, r13=C, r14=D
    # alpha at 152(%rsp), beta at 160(%rsp)

    # ============ Step 1: tmp = A * B ============
    # tmp is ni x nj, A is ni x nk, B is nk x nj

    movq    $0, 168(%rsp)     # i = 0
.L1_i:
    movq    168(%rsp), %r8    # r8 = i
    cmpq    %rax, %r8
    jge     .L1_done

    movq    $0, 176(%rsp)     # j = 0
.L1_j:
    movq    176(%rsp), %r9    # r9 = j
    cmpq    %rbx, %r9
    jge     .L1_next_i

    # Compute tmp[i*nj + j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    xorpd   %xmm0, %xmm0

    movq    $0, 184(%rsp)     # k = 0
.L1_k:
    movq    184(%rsp), %r15   # r15 = k
    cmpq    %rcx, %r15
    jge     .L1_k_done

    # a_idx = i*nk + k
    imulq   %rcx, %r8         # r8 = i*nk
    addq    %r15, %r8         # r8 = i*nk + k
    leaq    (%r11, %r8, 8), %r8    # r8 = &A[i*nk+k]

    # b_idx = k*nj + j
    imulq   %rbx, %r15        # r15 = k*nj
    addq    %r9, %r15         # r15 = k*nj + j
    leaq    (%r12, %r15, 8), %r15    # r15 = &B[k*nj+j]

    # sum += A[idx] * B[idx]
    movsd   (%r8), %xmm1
    movsd   (%r15), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    # k++
    addq    $1, 184(%rsp)
    jmp     .L1_k

.L1_k_done:
    # Store to tmp[i*nj + j]
    movq    168(%rsp), %r8    # r8 = i
    imulq   %rbx, %r8         # r8 = i*nj
    addq    %r9, %r8          # r8 = i*nj + j
    leaq    (%r10, %r8, 8), %r8    # r8 = &tmp[i*nj+j]
    movsd   %xmm0, (%r8)

    # j++
    addq    $1, 176(%rsp)
    jmp     .L1_j

.L1_next_i:
    # i++
    addq    $1, 168(%rsp)
    jmp     .L1_i

.L1_done:
    # ============ Step 2: D = beta*D + alpha*(tmp * C) ============
    # tmp: ni x nj, C: nj x nl, D: ni x nl
    # D[i*nl+l] = beta*D[i*nl+l] + alpha * sum_{j=0}^{nj-1} tmp[i*nj+j] * C[j*nl+l]

    movq    $0, 168(%rsp)     # i = 0
.L2_i:
    movq    168(%rsp), %r8    # r8 = i
    cmpq    %rax, %r8
    jge     .L2_done

    movq    $0, 192(%rsp)     # l = 0
.L2_l:
    movq    192(%rsp), %r9    # r9 = l
    cmpq    %rdx, %r9
    jge     .L2_next_i

    # sum = 0
    xorpd   %xmm0, %xmm0

    movq    $0, 176(%rsp)     # j = 0
.L2_j:
    movq    176(%rsp), %r15   # r15 = j
    cmpq    %rbx, %r15
    jge     .L2_j_done

    # tmp_idx = i*nj + j
    imulq   %rbx, %r8         # r8 = i*nj
    addq    %r15, %r8         # r8 = i*nj + j
    leaq    (%r10, %r8, 8), %r8    # r8 = &tmp[i*nj+j]

    # c_idx = j*nl + l
    imulq   %rdx, %r15        # r15 = j*nl
    addq    %r9, %r15         # r15 = j*nl + l
    leaq    (%r13, %r15, 8), %r15    # r15 = &C[j*nl+l]

    # sum += tmp[idx] * C[idx]
    movsd   (%r8), %xmm1
    movsd   (%r15), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    # j++
    addq    $1, 176(%rsp)
    jmp     .L2_j

.L2_j_done:
    # D[i*nl+l] = beta*D[i*nl+l] + alpha*sum
    # d_idx = i*nl + l
    movq    168(%rsp), %r8    # r8 = i
    imulq   %rdx, %r8         # r8 = i*nl
    addq    %r9, %r8          # r8 = i*nl + l
    leaq    (%r14, %r8, 8), %r8    # r8 = &D[i*nl+l]

    movsd   (%r8), %xmm1      # xmm1 = D[i*nl+l]
    movsd   160(%rsp), %xmm2  # xmm2 = beta
    mulsd   %xmm2, %xmm1      # xmm1 = beta*D
    movsd   152(%rsp), %xmm2  # xmm2 = alpha
    mulsd   %xmm0, %xmm2      # xmm2 = alpha*sum
    addsd   %xmm2, %xmm1      # xmm1 = beta*D + alpha*sum
    movsd   %xmm1, (%r8)      # D[i*nl+l] = xmm1

    # l++
    addq    $1, 192(%rsp)
    jmp     .L2_l

.L2_next_i:
    # i++
    addq    $1, 168(%rsp)
    jmp     .L2_i

.L2_done:
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
