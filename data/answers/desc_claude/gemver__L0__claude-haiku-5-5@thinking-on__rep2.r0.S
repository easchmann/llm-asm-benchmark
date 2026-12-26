# gemver for x86-64 Linux (System V ABI), GNU as, AT&T syntax.
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z);
#
# Register use:
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   r12 = w, r13 = x, r14 = y, r15 = z   (callee-saved, loaded from stack)
#   rbx = outer index, rbp = inner index, rax/r10/r11 = scratch
#
# Floating-point operation order matches the C reference (no FMA, no
# reassociation). Elementwise loops are vectorized with SSE2 packed ops.
# The reduction in step 4 stays sequential to keep the summation order.

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Stack arguments after 6 pushes (48 bytes) plus return address:
        # w at 56(%rsp), x at 64, y at 72, z at 80
        mov     56(%rsp), %r12
        mov     64(%rsp), %r13
        mov     72(%rsp), %r14
        mov     80(%rsp), %r15

        # ------------------------------------------------------------
        # Step 1: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
        # ------------------------------------------------------------
        xor     %ebx, %ebx
.L1_i:
        cmp     %rdi, %rbx
        jge     .L1_done
        movsd   (%rdx,%rbx,8), %xmm2       # u1[i]
        unpcklpd %xmm2, %xmm2              # broadcast
        movsd   (%r8,%rbx,8), %xmm3        # u2[i]
        unpcklpd %xmm3, %xmm3              # broadcast
        mov     %rbx, %rax
        imul    %rdi, %rax                 # i*n
        lea     (%rsi,%rax,8), %r10        # &A[i*n]
        xor     %ebp, %ebp
.L1_jv:
        lea     2(%rbp), %r11
        cmp     %rdi, %r11
        jg      .L1_jt
        movupd  (%rcx,%rbp,8), %xmm4       # v1[j..j+1]
        mulpd   %xmm2, %xmm4               # u1[i]*v1[j]
        movupd  (%r10,%rbp,8), %xmm6       # A[i*n+j..]
        addpd   %xmm4, %xmm6               # A + u1*v1
        movupd  (%r9,%rbp,8), %xmm5        # v2[j..]
        mulpd   %xmm3, %xmm5               # u2[i]*v2[j]
        addpd   %xmm5, %xmm6               # (A + u1*v1) + u2*v2
        movupd  %xmm6, (%r10,%rbp,8)
        add     $2, %rbp
        jmp     .L1_jv
.L1_jt:
        cmp     %rdi, %rbp
        jge     .L1_inext
        movsd   (%rcx,%rbp,8), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   (%r10,%rbp,8), %xmm6
        addsd   %xmm4, %xmm6
        movsd   (%r9,%rbp,8), %xmm5
        mulsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, (%r10,%rbp,8)
        inc     %rbp
        jmp     .L1_jt
.L1_inext:
        inc     %rbx
        jmp     .L1_i
.L1_done:

        # ------------------------------------------------------------
        # Step 2: x[i] = x[i] + beta*A[j*n+i]*y[j]
        # Loop order is j outer, i inner. For each x[i], contributions
        # are still added in ascending j, so the result is unchanged.
        # ------------------------------------------------------------
        unpcklpd %xmm1, %xmm1              # xmm1 = [beta, beta]
        xor     %ebx, %ebx
.L2_j:
        cmp     %rdi, %rbx
        jge     .L2_done
        movsd   (%r14,%rbx,8), %xmm2       # y[j]
        unpcklpd %xmm2, %xmm2              # broadcast
        mov     %rbx, %rax
        imul    %rdi, %rax                 # j*n
        lea     (%rsi,%rax,8), %r10        # &A[j*n]
        xor     %ebp, %ebp
.L2_iv:
        lea     2(%rbp), %r11
        cmp     %rdi, %r11
        jg      .L2_it
        movupd  (%r10,%rbp,8), %xmm4       # A[j*n+i..]
        mulpd   %xmm1, %xmm4               # beta*A
        mulpd   %xmm2, %xmm4               # (beta*A)*y[j]
        movupd  (%r13,%rbp,8), %xmm5       # x[i..]
        addpd   %xmm4, %xmm5
        movupd  %xmm5, (%r13,%rbp,8)
        add     $2, %rbp
        jmp     .L2_iv
.L2_it:
        cmp     %rdi, %rbp
        jge     .L2_inext
        movsd   (%r10,%rbp,8), %xmm4
        mulsd   %xmm1, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   (%r13,%rbp,8), %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, (%r13,%rbp,8)
        inc     %rbp
        jmp     .L2_it
.L2_inext:
        inc     %rbx
        jmp     .L2_j
.L2_done:

        # ------------------------------------------------------------
        # Step 3: x[i] = x[i] + z[i]
        # ------------------------------------------------------------
        xor     %ebx, %ebx
.L3_v:
        lea     2(%rbx), %r11
        cmp     %rdi, %r11
        jg      .L3_t
        movupd  (%r13,%rbx,8), %xmm4
        movupd  (%r15,%rbx,8), %xmm5
        addpd   %xmm5, %xmm4
        movupd  %xmm4, (%r13,%rbx,8)
        add     $2, %rbx
        jmp     .L3_v
.L3_t:
        cmp     %rdi, %rbx
        jge     .L3_done
        movsd   (%r13,%rbx,8), %xmm4
        addsd   (%r15,%rbx,8), %xmm4
        movsd   %xmm4, (%r13,%rbx,8)
        inc     %rbx
        jmp     .L3_t
.L3_done:

        # ------------------------------------------------------------
        # Step 4: w[i] = w[i] + alpha*A[i*n+j]*x[j]
        # Sequential accumulation over j, matching the reference order.
        # ------------------------------------------------------------
        xor     %ebx, %ebx
.L4_i:
        cmp     %rdi, %rbx
        jge     .L4_done
        mov     %rbx, %rax
        imul    %rdi, %rax                 # i*n
        lea     (%rsi,%rax,8), %r10        # &A[i*n]
        movsd   (%r12,%rbx,8), %xmm3       # acc = w[i]
        xor     %ebp, %ebp
.L4_j:
        cmp     %rdi, %rbp
        jge     .L4_store
        movsd   (%r10,%rbp,8), %xmm4       # A[i*n+j]
        mulsd   %xmm0, %xmm4               # alpha*A
        mulsd   (%r13,%rbp,8), %xmm4       # *x[j]
        addsd   %xmm4, %xmm3               # acc += term
        inc     %rbp
        jmp     .L4_j
.L4_store:
        movsd   %xmm3, (%r12,%rbx,8)
        inc     %rbx
        jmp     .L4_i
.L4_done:

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
