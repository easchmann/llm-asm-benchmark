# gemver for x86-64 Linux, System V ABI, GNU as (AT&T syntax).
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register assignment on entry:
#   rdi=n  xmm0=alpha  xmm1=beta  rsi=A  rdx=u1  rcx=v1  r8=u2  r9=v2
#   stack: w, x, y, z
#
# Uses SSE2 only. Vector loops work on 2 doubles at a time, with a scalar
# tail. Floating-point operations keep the reference evaluation order, so
# results match the C code (no reassociation). The w update is scalar,
# because vectorizing it would reorder the sum over j.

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
        sub     $32, %rsp               # local slots: 0=w, 8=x, 16=y, 24=z

        # Copy stack arguments into local slots.
        # Entry: w at 8(%rsp), x at 16, y at 24, z at 32 (relative to entry rsp).
        # After 6 pushes and sub 32: offsets are 88, 96, 104, 112.
        mov     88(%rsp), %rax
        mov     %rax, 0(%rsp)
        mov     96(%rsp), %rax
        mov     %rax, 8(%rsp)
        mov     104(%rsp), %rax
        mov     %rax, 16(%rsp)
        mov     112(%rsp), %rax
        mov     %rax, 24(%rsp)

        # Keep the arguments in callee-saved or low-numbered registers.
        mov     %rdi, %r12              # r12 = n
        mov     %rsi, %r13              # r13 = A
        mov     %rdx, %r14              # r14 = u1
        mov     %rcx, %r15              # r15 = v1
        mov     %r8,  %rbx              # rbx = u2
        mov     %r9,  %rbp              # rbp = v2

        movapd  %xmm0, %xmm14           # xmm14 low = alpha
        movapd  %xmm1, %xmm15           # xmm15 low = beta
        unpcklpd %xmm15, %xmm15         # xmm15 = [beta, beta]

        # ------------------------------------------------------------
        # Phase 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
        # ------------------------------------------------------------
        xor     %r10, %r10             # i = 0
        mov     %r13, %r11             # r11 = &A[i][0]
.L1_i:
        cmp     %r12, %r10
        jge     .L1_done

        movsd   (%r14,%r10,8), %xmm2    # u1[i]
        unpcklpd %xmm2, %xmm2           # broadcast
        movsd   (%rbx,%r10,8), %xmm3    # u2[i]
        unpcklpd %xmm3, %xmm3           # broadcast

        xor     %rcx, %rcx             # j = 0
        mov     %r12, %rdx
        and     $-2, %rdx              # rdx = n rounded down to even
.L1_j2:
        cmp     %rdx, %rcx
        jge     .L1_j1
        movupd  (%r15,%rcx,8), %xmm4    # v1[j..j+1]
        mulpd   %xmm2, %xmm4            # u1[i]*v1[j]
        movupd  (%r11,%rcx,8), %xmm5    # A[i][j..j+1]
        addpd   %xmm4, %xmm5            # A + u1*v1
        movupd  (%rbp,%rcx,8), %xmm6    # v2[j..j+1]
        mulpd   %xmm3, %xmm6            # u2[i]*v2[j]
        addpd   %xmm6, %xmm5            # + u2*v2
        movupd  %xmm5, (%r11,%rcx,8)
        add     $2, %rcx
        jmp     .L1_j2
.L1_j1:
        cmp     %r12, %rcx
        jge     .L1_next
        movsd   (%r15,%rcx,8), %xmm4
        mulsd   %xmm2, %xmm4
        movsd   (%r11,%rcx,8), %xmm5
        addsd   %xmm4, %xmm5
        movsd   (%rbp,%rcx,8), %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm5, (%r11,%rcx,8)
.L1_next:
        lea     (%r11,%r12,8), %r11     # next row
        inc     %r10
        jmp     .L1_i
.L1_done:

        # ------------------------------------------------------------
        # Phase 2: x[i] = x[i] + beta*A[j][i]*y[j]
        # Outer loop over j, inner vector loop over i. For each x[i],
        # contributions are still added in increasing j order.
        # ------------------------------------------------------------
        mov     8(%rsp), %rdi           # rdi = x
        mov     16(%rsp), %rsi          # rsi = y
        xor     %r10, %r10             # j = 0
        mov     %r13, %r11             # r11 = &A[j][0]
.L2_j:
        cmp     %r12, %r10
        jge     .L2_done

        movsd   (%rsi,%r10,8), %xmm2    # y[j]
        unpcklpd %xmm2, %xmm2           # broadcast

        xor     %rcx, %rcx             # i = 0
        mov     %r12, %rdx
        and     $-2, %rdx
.L2_i2:
        cmp     %rdx, %rcx
        jge     .L2_i1
        movupd  (%r11,%rcx,8), %xmm4    # A[j][i..i+1]
        mulpd   %xmm15, %xmm4           # * beta
        mulpd   %xmm2, %xmm4            # * y[j]
        movupd  (%rdi,%rcx,8), %xmm5    # x[i..i+1]
        addpd   %xmm4, %xmm5
        movupd  %xmm5, (%rdi,%rcx,8)
        add     $2, %rcx
        jmp     .L2_i2
.L2_i1:
        cmp     %r12, %rcx
        jge     .L2_next
        movsd   (%r11,%rcx,8), %xmm4
        mulsd   %xmm15, %xmm4
        mulsd   %xmm2, %xmm4
        movsd   (%rdi,%rcx,8), %xmm5
        addsd   %xmm4, %xmm5
        movsd   %xmm5, (%rdi,%rcx,8)
.L2_next:
        lea     (%r11,%r12,8), %r11
        inc     %r10
        jmp     .L2_j
.L2_done:

        # ------------------------------------------------------------
        # Phase 3: x[i] = x[i] + z[i]
        # ------------------------------------------------------------
        mov     8(%rsp), %rdi           # x
        mov     24(%rsp), %rdx          # z
        xor     %rcx, %rcx
.L3:
        cmp     %r12, %rcx
        jge     .L3_done
        movsd   (%rdi,%rcx,8), %xmm0
        addsd   (%rdx,%rcx,8), %xmm0
        movsd   %xmm0, (%rdi,%rcx,8)
        inc     %rcx
        jmp     .L3
.L3_done:

        # ------------------------------------------------------------
        # Phase 4: w[i] = w[i] + alpha*A[i][j]*x[j]
        # Scalar: summing over j must keep its order.
        # ------------------------------------------------------------
        mov     0(%rsp), %r9            # w
        mov     8(%rsp), %rdi           # x
        xor     %r10, %r10             # i = 0
        mov     %r13, %r11             # r11 = &A[i][0]
.L4_i:
        cmp     %r12, %r10
        jge     .L4_done
        movsd   (%r9,%r10,8), %xmm2     # acc = w[i]
        xor     %rcx, %rcx             # j = 0
.L4_j:
        cmp     %r12, %rcx
        jge     .L4_store
        movsd   (%r11,%rcx,8), %xmm3    # A[i][j]
        mulsd   %xmm14, %xmm3           # * alpha
        movsd   (%rdi,%rcx,8), %xmm4    # x[j]
        mulsd   %xmm4, %xmm3            # * x[j]
        addsd   %xmm3, %xmm2            # acc += term
        inc     %rcx
        jmp     .L4_j
.L4_store:
        movsd   %xmm2, (%r9,%r10,8)
        lea     (%r11,%r12,8), %r11
        inc     %r10
        jmp     .L4_i
.L4_done:

        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
