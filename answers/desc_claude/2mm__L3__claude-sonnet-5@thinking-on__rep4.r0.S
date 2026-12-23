    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Integer args:  rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=tmp  r9=A
# Stack args:    [rsp+8]=B  [rsp+16]=C  [rsp+24]=D   (at entry)
# FP args:       xmm0=alpha  xmm1=beta
#
# Persistent register assignment for the whole function body:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = tmp
#   r9  = A
#   rbx = B
#   r12 = C
#   r13 = D
#   xmm0 = alpha
#   xmm1 = beta
#
# Scratch registers used inside the loops: rax, r10, r11, r14, r15, rbp

mm2:
    # Load the three stack-passed pointers before touching rbx/rbp/r12-r15
    mov     8(%rsp), %r10        # B
    mov     16(%rsp), %r11       # C
    mov     24(%rsp), %rax       # D

    # Save callee-saved registers we will use as persistent/scratch regs
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %r10, %rbx           # B
    mov     %r11, %r12           # C
    mov     %rax, %r13           # D

    # ---------------------------------------------------------------
    # Phase 1: tmp[i*nj+j] = alpha * sum_k A[i*nk+k] * B[k*nj+j]
    # ---------------------------------------------------------------
    xor     %r10, %r10            # i = 0
.Lp1_i:
    cmp     %rdi, %r10
    jge     .Lp1_i_end

    xor     %r11, %r11            # j = 0
.Lp1_j:
    cmp     %rsi, %r11
    jge     .Lp1_j_end

    # pA = A + i*nk*8
    mov     %r10, %r15
    imul    %rdx, %r15
    lea     (%r9,%r15,8), %r14

    # pB = B + j*8   (row stride of B is nj -> nj*8 bytes)
    lea     (%rbx,%r11,8), %rbp

    xorpd   %xmm2, %xmm2
    xor     %rax, %rax            # k = 0
.Lp1_k:
    cmp     %rdx, %rax
    jge     .Lp1_k_end

    movsd   (%r14), %xmm3
    movsd   (%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    add     $8, %r14
    lea     (%rbp,%rsi,8), %rbp

    inc     %rax
    jmp     .Lp1_k
.Lp1_k_end:

    mulsd   %xmm0, %xmm2          # * alpha

    # addr = tmp + (i*nj+j)*8
    mov     %r10, %r15
    imul    %rsi, %r15
    add     %r11, %r15
    lea     (%r8,%r15,8), %r15
    movsd   %xmm2, (%r15)

    inc     %r11
    jmp     .Lp1_j
.Lp1_j_end:

    inc     %r10
    jmp     .Lp1_i
.Lp1_i_end:

    # ---------------------------------------------------------------
    # Phase 2: D[i*nl+l] = beta*D[i*nl+l] + sum_j tmp[i*nj+j]*C[j*nl+l]
    # (nk and A, B are no longer needed, rdx/r9/rbx reused as scratch)
    # ---------------------------------------------------------------
    xor     %r10, %r10            # i = 0
.Lp2_i:
    cmp     %rdi, %r10
    jge     .Lp2_i_end

    xor     %r11, %r11            # l = 0
.Lp2_l:
    cmp     %rcx, %r11
    jge     .Lp2_l_end

    # addr_D = D + (i*nl+l)*8
    mov     %r10, %r9
    imul    %rcx, %r9
    add     %r11, %r9
    lea     (%r13,%r9,8), %r9

    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2          # beta * D[i][l]

    # pTmp = tmp + i*nj*8
    mov     %r10, %rdx
    imul    %rsi, %rdx
    lea     (%r8,%rdx,8), %r14

    # pC = C + l*8  (row stride of C is nl -> nl*8 bytes)
    lea     (%r12,%r11,8), %rbp

    xor     %rax, %rax            # j = 0
.Lp2_j:
    cmp     %rsi, %rax
    jge     .Lp2_j_end

    movsd   (%r14), %xmm3
    movsd   (%rbp), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    add     $8, %r14
    lea     (%rbp,%rcx,8), %rbp

    inc     %rax
    jmp     .Lp2_j
.Lp2_j_end:

    movsd   %xmm2, (%r9)

    inc     %r11
    jmp     .Lp2_l
.Lp2_l_end:

    inc     %r10
    jmp     .Lp2_i
.Lp2_i_end:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size mm2, .-mm2
