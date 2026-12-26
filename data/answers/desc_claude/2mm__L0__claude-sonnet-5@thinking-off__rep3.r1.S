# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV AMD64 argument registers on entry:
#  rdi = ni
#  rsi = nj
#  rdx = nk
#  rcx = nl
#  xmm0 = alpha
#  xmm1 = beta
#  r8   = tmp
#  r9   = A
#  stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D  (rsp+0 = return address at entry)

.text
.globl mm2
.type mm2,@function

mm2:
    # Fetch stack args first, before touching rsp with pushes.
    movq    8(%rsp), %r10        # B
    movq    16(%rsp), %r11       # C
    movq    24(%rsp), %rax       # D

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Stable callee-saved registers used throughout:
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %rbx          # tmp
    movq    %r9,  %rbp          # A
    # r10 = B, r11 = C (kept as-is, not clobbered in phase 1)
    # D (in %rax) and C (in %r11) both need to survive through phase 2
    # where r8..r11 are used as scratch. Save C and D on the stack.
    pushq   %rax                 # [rsp+0] = D
    pushq   %r11                 # [rsp+8] = C  (now also keep stack 16B aligned)

    movsd   %xmm0, %xmm8        # alpha
    movsd   %xmm1, %xmm9        # beta

    #########################################################################
    # Phase 1: tmp[i*nj+j] = sum_k alpha * A[i*nk+k] * B[k*nj+j]
    #########################################################################
    xorq    %rcx, %rcx              # i = 0
.p1_i:
    cmpq    %r12, %rcx
    jge     .p1_i_done

    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%rbp,%rax,8), %r8      # r8 = A_row = A + i*nk

    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %r9      # r9 = tmp_row = tmp + i*nj

    xorq    %rdx, %rdx              # j = 0
.p1_j:
    cmpq    %r13, %rdx
    jge     .p1_j_done

    xorpd   %xmm2, %xmm2            # acc = 0.0
    xorq    %rsi, %rsi              # k = 0

.p1_k:
    cmpq    %r14, %rsi
    jge     .p1_k_done

    movsd   (%r8,%rsi,8), %xmm3     # A[i*nk+k]
    mulsd   %xmm8, %xmm3            # alpha * A[i*nk+k]

    movq    %rsi, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    movsd   (%r10,%rax,8), %xmm4    # B[k*nj+j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rsi
    jmp     .p1_k
.p1_k_done:
    movsd   %xmm2, (%r9,%rdx,8)     # tmp[i*nj+j] = acc

    incq    %rdx
    jmp     .p1_j
.p1_j_done:

    incq    %rcx
    jmp     .p1_i
.p1_i_done:

    #########################################################################
    # Phase 2: D[i*nl+j] = beta*D[i*nl+j] + sum_k tmp[i*nj+k]*C[k*nl+j]
    #########################################################################
    movq    8(%rsp), %r11           # reload C pointer
    movq    0(%rsp), %r10           # reload D pointer (reuse r10, B no longer needed)

    xorq    %rcx, %rcx              # i = 0
.p2_i:
    cmpq    %r12, %rcx
    jge     .p2_i_done

    movq    %rcx, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %r8      # r8 = tmp_row = tmp + i*nj

    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r10,%rax,8), %r9      # r9 = D_row = D + i*nl

    xorq    %rdx, %rdx              # j = 0
.p2_j:
    cmpq    %r15, %rdx
    jge     .p2_j_done

    movsd   (%r9,%rdx,8), %xmm2     # D[i*nl+j]
    mulsd   %xmm9, %xmm2            # *= beta

    xorq    %rsi, %rsi              # k = 0
.p2_k:
    cmpq    %r13, %rsi
    jge     .p2_k_done

    movsd   (%r8,%rsi,8), %xmm3     # tmp[i*nj+k]

    movq    %rsi, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    movsd   (%r11,%rax,8), %xmm4    # C[k*nl+j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rsi
    jmp     .p2_k
.p2_k_done:
    movsd   %xmm2, (%r9,%rdx,8)     # store D[i*nl+j]

    incq    %rdx
    jmp     .p2_j
.p2_j_done:

    incq    %rcx
    jmp     .p2_i
.p2_i_done:

    addq    $16, %rsp               # discard saved D and C pointers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm2, .-mm2
