    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   (stack) = r

bicg:
    push    %rbp
    mov     %rsp, %rbp

    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load arguments into callee-saved regs
    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # s
    mov     %r8,  %rbx          # q
    mov     %r9,  %rcx          # p (temp in rcx)
    mov     16(%rbp), %r8       # r  (stack arg)

    # Step 1: set s[0..m-1] to 0
    xor     %eax, %eax
    test    %r12, %r12
    jle     .Lskip_s_zero
    mov     %r15, %rdi
    xor     %esi, %esi
    mov     %r12, %rdx
    # use rep stosq to zero (qword) 
    mov     %rdi, %rax          # we'll use stosq
    cld
    rep stosq
    .Lskip_s_zero:

    # Loop over rows i = 0 .. n-1
    xor     %r9d, %r9d          # i = 0 
.Lrow_loop:
    cmp     %r13, %r9
    jge     .Ldone

    # Compute q[i] = sum_j A[i*m + j] * p[j]
    # We'll accumulate in xmm0 (double)
    xorpd   %xmm0, %xmm0
    xor     %r10d, %r10d        # j = 0
    # row_base = A + i*m
    mov     %r9, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %r11 # row pointer

.Lp_loop:
    cmp     %r12, %r10
    jge     .Lp_done
    movsd   (%r11,%r10,8), %xmm1    # A[i][j]
    mulsd   (%rcx,%r10,8), %xmm1    # * p[j]
    addsd   %xmm1, %xmm0
    inc     %r10
    jmp     .Lp_loop
.Lp_done:
    movsd   %xmm0, (%rbx,%r9,8)   # q[i] = sum

    # Now update s[j] += r[i] * A[i][j] for each j
    movsd   (%r8,%r9,8), %xmm2    # r[i]
    xor     %r10d, %r10d          # j = 0
.Ls_loop:
    cmp     %r12, %r10
    jge     .Ls_done
    movsd   (%r11,%r10,8), %xmm3      # A[i][j]
    mulsd   %xmm2, %xmm3              # r[i] * A[i][j]
    movsd   (%r15,%r10,8), %xmm4      # s[j]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%r10,8)
    inc     %r10
    jmp     .Ls_loop
.Ls_done:

    inc     %r9
    jmp     .Lrow_loop

.Ldone:
    # restore callee-saved
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size bicg, .-bicg
