# gemver: GEMVER kernel implementation in x86-64 AT&T syntax assembly
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 calling convention:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z  (at [rsp+8], [rsp+16], [rsp+24], [rsp+32] on entry)

    .text
    .globl gemver
    .type gemver,@function
gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # after 6 pushes (48 bytes), stack args originally at entry-rsp+8/16/24/32
    # are now at current-rsp+56/64/72/80

    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # A
    mov     %rdx, %r14          # u1
    mov     %rcx, %r15          # v1
    mov     %r8,  %rbx          # u2
    mov     %r9,  %rbp          # v2
    mov     56(%rsp), %r8       # w
    mov     64(%rsp), %r9       # x
    mov     72(%rsp), %r10      # y
    mov     80(%rsp), %r11      # z

    movapd  %xmm0, %xmm14       # alpha
    movapd  %xmm1, %xmm15       # beta

    #-----------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #-----------------------------------------------------------
    xor     %rcx, %rcx          # i = 0
.step1_outer:
    cmp     %r12, %rcx
    jge     .step1_end
    movsd   (%r14,%rcx,8), %xmm2   # u1[i]
    movsd   (%rbx,%rcx,8), %xmm3   # u2[i]
    mov     %rcx, %rax
    imul    %r12, %rax             # i*n
    lea     (%r13,%rax,8), %rsi    # row pointer &A[i][0]
    xor     %rdx, %rdx             # j = 0
.step1_inner:
    cmp     %r12, %rdx
    jge     .step1_inner_end
    movsd   (%r15,%rdx,8), %xmm4   # v1[j]
    mulsd   %xmm2, %xmm4
    movsd   (%rbp,%rdx,8), %xmm5   # v2[j]
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    movsd   (%rsi,%rdx,8), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rsi,%rdx,8)
    inc     %rdx
    jmp     .step1_inner
.step1_inner_end:
    inc     %rcx
    jmp     .step1_outer
.step1_end:

    #-----------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i]*y[j]
    #-----------------------------------------------------------
    mov     %r12, %rax
    shl     $3, %rax            # row stride in bytes = n*8
    xor     %rcx, %rcx          # i = 0
.step2_outer:
    cmp     %r12, %rcx
    jge     .step2_end
    lea     (%r13,%rcx,8), %rsi # &A[0][i]
    mov     %r10, %rdi          # y pointer
    xorpd   %xmm4, %xmm4        # sum = 0
    xor     %rdx, %rdx          # j = 0
.step2_inner:
    cmp     %r12, %rdx
    jge     .step2_inner_end
    movsd   (%rsi), %xmm5       # A[j][i]
    movsd   (%rdi), %xmm6       # y[j]
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    add     %rax, %rsi          # advance by row stride
    add     $8, %rdi
    inc     %rdx
    jmp     .step2_inner
.step2_inner_end:
    mulsd   %xmm15, %xmm4       # beta * sum
    movsd   (%r9,%rcx,8), %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, (%r9,%rcx,8)
    inc     %rcx
    jmp     .step2_outer
.step2_end:

    #-----------------------------------------------------------
    # Step 3: x[i] += z[i]
    #-----------------------------------------------------------
    xor     %rcx, %rcx
.step3_loop:
    cmp     %r12, %rcx
    jge     .step3_end
    movsd   (%r9,%rcx,8), %xmm4
    movsd   (%r11,%rcx,8), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r9,%rcx,8)
    inc     %rcx
    jmp     .step3_loop
.step3_end:

    #-----------------------------------------------------------
    # Step 4: w[i] += alpha * sum_j A[i][j]*x[j]
    #-----------------------------------------------------------
    xor     %rcx, %rcx          # i = 0
.step4_outer:
    cmp     %r12, %rcx
    jge     .step4_end
    mov     %rcx, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rsi # &A[i][0]
    mov     %r9, %rdi           # x pointer
    xorpd   %xmm4, %xmm4        # sum = 0
    xor     %rdx, %rdx          # j = 0
.step4_inner:
    cmp     %r12, %rdx
    jge     .step4_inner_end
    movsd   (%rsi,%rdx,8), %xmm5  # A[i][j]
    movsd   (%rdi), %xmm6          # x[j]
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    add     $8, %rdi
    inc     %rdx
    jmp     .step4_inner
.step4_inner_end:
    mulsd   %xmm14, %xmm4       # alpha * sum
    movsd   (%r8,%rcx,8), %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, (%r8,%rcx,8)
    inc     %rcx
    jmp     .step4_outer
.step4_end:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemver, .-gemver
