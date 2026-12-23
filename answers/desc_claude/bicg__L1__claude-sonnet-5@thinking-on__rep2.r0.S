    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# rdi = m
# rsi = n
# rdx = A
# rcx = s
# r8  = q
# r9  = p
# r pointer (7th arg) passed on stack
#
# Algorithm:
#   s[0..m-1] = 0
#   for i in 0..n-1:
#       q[i] = sum_j A[i][j] * p[j]
#       for j in 0..m-1:
#           s[j] += r[i] * A[i][j]

bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r15

    # load 7th argument (r pointer) from stack.
    # 4 pushes = 32 bytes, plus 8 bytes return address -> offset 40
    mov     40(%rsp), %r12         # r12 = r pointer

    # ---- zero s[0..m-1] ----
    xorpd   %xmm0, %xmm0
    xor     %rax, %rax
.Lzero_loop:
    cmp     %rax, %rdi
    jle     .Lzero_done
    movsd   %xmm0, (%rcx, %rax, 8)
    inc     %rax
    jmp     .Lzero_loop
.Lzero_done:

    mov     %rdi, %r15             # r15 = m (saved for inner loop bound)
    mov     %rdx, %r13             # r13 = current row pointer, starts at A
    lea     (,%rdi,8), %r11        # r11 = m*8 (row stride in bytes)

.Louter_loop:
    test    %rsi, %rsi
    jle     .Ldone

    movsd   (%r12), %xmm5          # xmm5 = r[i]
    xorpd   %xmm1, %xmm1           # q accumulator for this row
    xor     %rbx, %rbx             # j = 0

.Linner_loop:
    cmp     %rbx, %r15
    jle     .Linner_done

    movsd   (%r13, %rbx, 8), %xmm2 # xmm2 = A[i][j]
    movsd   (%r9, %rbx, 8), %xmm3  # xmm3 = p[j]
    mulsd   %xmm2, %xmm3           # xmm3 = A[i][j] * p[j]
    addsd   %xmm3, %xmm1           # q_acc += A[i][j]*p[j]

    movsd   (%rcx, %rbx, 8), %xmm4 # xmm4 = s[j]
    mulsd   %xmm5, %xmm2           # xmm2 = A[i][j] * r[i]
    addsd   %xmm2, %xmm4           # xmm4 = s[j] + A[i][j]*r[i]
    movsd   %xmm4, (%rcx, %rbx, 8) # store s[j]

    inc     %rbx
    jmp     .Linner_loop

.Linner_done:
    movsd   %xmm1, (%r8)           # q[i] = q_acc
    add     $8, %r8                # advance q pointer
    add     %r11, %r13             # advance row pointer by m*8
    add     $8, %r12               # advance r pointer
    dec     %rsi
    jmp     .Louter_loop

.Ldone:
    pop     %r15
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size bicg, .-bicg
