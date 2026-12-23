# gemver -- void gemver(long n, double alpha, double beta,
#                       double *A, const double *u1, const double *v1,
#                       const double *u2, const double *v2,
#                       double *w, double *x, const double *y, const double *z)
#
# ABI: n=rdi, A=rsi, u1=rdx, v1=rcx, u2=r8, v2=r9,
#      alpha=xmm0, beta=xmm1, w/x/y/z on stack.
# After 5 pushes: w=48(%rsp), x=56(%rsp), y=64(%rsp), z=72(%rsp).
#
# Register use:
#   rdi = n            rsi = A base        r15 = n & -4 (vector bound)
#   rdx = u1           rcx = v1            r8  = u2       r9 = v2
#   r10 = w            r11 = x             rbx = y        r12 = z
#   r13 = current row of A                 r14 = row index i
#   rax = column index j
#   xmm0 = alpha (kept), ymm2 = [beta,beta,beta,beta], ymm3-ymm7 scratch
#
# Only AVX (no AVX2) instructions are used.

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     48(%rsp), %r10          # w
    mov     56(%rsp), %r11          # x
    mov     64(%rsp), %rbx          # y
    mov     72(%rsp), %r12          # z

    mov     %rdi, %r15
    and     $-4, %r15               # r15 = n & -4

    # ymm2 = [beta, beta, beta, beta] (AVX-only splat)
    vunpcklpd %xmm1, %xmm1, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    # ---------------------------------------------------------------
    # Step 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------------
    xor     %r14, %r14              # i = 0
.L1_row:
    cmp     %rdi, %r14
    jge     .L1_done
    mov     %r14, %r13
    imul    %rdi, %r13              # r13 = i*n
    lea     (%rsi,%r13,8), %r13     # r13 = &A[i][0]
    vbroadcastsd (%rdx,%r14,8), %ymm4   # broadcast u1[i] (AVX mem form)
    vbroadcastsd (%r8,%r14,8),  %ymm5   # broadcast u2[i]
    xor     %eax, %eax              # j = 0
.L1_vec:
    cmp     %r15, %rax
    jge     .L1_tail
    vmovupd (%r13,%rax,8), %ymm6    # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm7    # v1[j..j+3]
    vmulpd  %ymm7, %ymm4, %ymm7     # u1[i]*v1[j..]
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd (%r9,%rax,8), %ymm7     # v2[j..j+3]
    vmulpd  %ymm7, %ymm5, %ymm7     # u2[i]*v2[j..]
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    add     $4, %rax
    jmp     .L1_vec
.L1_tail:
    cmp     %rdi, %rax
    jge     .L1_next
    vmovsd  (%r13,%rax,8), %xmm6
    vmovsd  (%rcx,%rax,8), %xmm7
    vmulsd  %xmm7, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  (%r9,%rax,8), %xmm7
    vmulsd  %xmm7, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rax,8)
    inc     %rax
    jmp     .L1_tail
.L1_next:
    inc     %r14
    jmp     .L1_row
.L1_done:

    # ---------------------------------------------------------------
    # Step 2: x[c] = x[c] + beta * sum_r A[r][c]*y[r]
    #   row by row: x[c] += (beta*y[r]) * A[r][c]
    # ---------------------------------------------------------------
    xor     %r14, %r14              # r = 0
.L2_row:
    cmp     %rdi, %r14
    jge     .L2_done
    mov     %r14, %r13
    imul    %rdi, %r13
    lea     (%rsi,%r13,8), %r13     # r13 = &A[r][0]
    vbroadcastsd (%rbx,%r14,8), %ymm4   # broadcast y[r]
    vmulpd  %ymm2, %ymm4, %ymm4         # beta*y[r] in all lanes
    xor     %eax, %eax              # j = 0
.L2_vec:
    cmp     %r15, %rax
    jge     .L2_tail
    vmovupd (%r13,%rax,8), %ymm7    # A[r][j..j+3]
    vmovupd (%r11,%rax,8), %ymm6    # x[j..j+3]
    vmulpd  %ymm7, %ymm4, %ymm7     # beta*y[r]*A[r][j..]
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)
    add     $4, %rax
    jmp     .L2_vec
.L2_tail:
    cmp     %rdi, %rax
    jge     .L2_next
    vmovsd  (%r13,%rax,8), %xmm7
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  %xmm7, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)
    inc     %rax
    jmp     .L2_tail
.L2_next:
    inc     %r14
    jmp     .L2_row
.L2_done:

    # ---------------------------------------------------------------
    # Step 3: x[j] = x[j] + z[j]
    # ---------------------------------------------------------------
    xor     %eax, %eax              # j = 0
.L3_vec:
    cmp     %r15, %rax
    jge     .L3_tail
    vmovupd (%r11,%rax,8), %ymm6
    vmovupd (%r12,%rax,8), %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)
    add     $4, %rax
    jmp     .L3_vec
.L3_tail:
    cmp     %rdi, %rax
    jge     .L3_done
    vmovsd  (%r11,%rax,8), %xmm6
    vmovsd  (%r12,%rax,8), %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)
    inc     %rax
    jmp     .L3_tail
.L3_done:

    # ---------------------------------------------------------------
    # Step 4: w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
    # ---------------------------------------------------------------
    xor     %r14, %r14              # i = 0
.L4_row:
    cmp     %rdi, %r14
    jge     .L4_done
    mov     %r14, %r13
    imul    %rdi, %r13
    lea     (%rsi,%r13,8), %r13     # r13 = &A[i][0]
    vxorpd  %ymm3, %ymm3, %ymm3     # lane accumulator = 0
    xor     %eax, %eax              # j = 0
.L4_vec:
    cmp     %r15, %rax
    jge     .L4_reduce
    vmovupd (%r13,%rax,8), %ymm6    # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm7    # x[j..j+3]
    vmulpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    add     $4, %rax
    jmp     .L4_vec
.L4_reduce:                         # horizontal sum of ymm3 -> xmm3 (low)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
.L4_tail:
    cmp     %rdi, %rax
    jge     .L4_store
    vmovsd  (%r13,%rax,8), %xmm6
    vmovsd  (%r11,%rax,8), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    inc     %rax
    jmp     .L4_tail
.L4_store:
    vmulsd  %xmm0, %xmm3, %xmm3     # alpha * dot
    vmovsd  (%r10,%r14,8), %xmm6    # w[i]
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)
    inc     %r14
    jmp     .L4_row
.L4_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
