# atax: y = A^T (A x), computed row by row as described in the spec.
#
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Arguments (System V AMD64):
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register use:
#   r12 = rows remaining, r13 = n, r11 = n rounded down to even
#   r14 = pointer to current row of A, rbx = x, r15 = y, rbp = tmp
#   r10 = row index i, rax = column index j
#   xmm0 = dot-product accumulator, xmm7 = broadcast tmp[i]
#
# Uses SSE2 only, with 2-wide packed operations and a scalar tail.
# No calls are made. Callee-saved registers are preserved.

        .text
        .globl  atax
        .type   atax, @function

atax:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # r12 = m
        mov     %rsi, %r13              # r13 = n
        mov     %rdx, %r14              # r14 = A (current row pointer)
        mov     %rcx, %rbx              # rbx = x
        mov     %r8,  %r15              # r15 = y
        mov     %r9,  %rbp              # rbp = tmp

        # ---- y[0..n-1] = 0 ----
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
.Lzero:
        cmp     %r13, %rax
        jge     .Lzero_done
        movsd   %xmm0, (%r15,%rax,8)
        inc     %rax
        jmp     .Lzero
.Lzero_done:

        mov     %r13, %r11
        and     $-2, %r11               # r11 = n & ~1 (packed-loop bound)
        xor     %r10d, %r10d            # i = 0

# ---- for each row i ----
.Louter:
        test    %r12, %r12
        jz      .Ldone

        # tmp[i] = sum_j A[i][j] * x[j]
        xorpd   %xmm0, %xmm0
        xor     %eax, %eax
.Ldot2:
        cmp     %r11, %rax
        jge     .Ldot_tail
        movupd  (%r14,%rax,8), %xmm1
        movupd  (%rbx,%rax,8), %xmm2
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0
        add     $2, %rax
        jmp     .Ldot2
.Ldot_tail:
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1           # xmm1.low = xmm0.high
        addsd   %xmm1, %xmm0            # xmm0.low = sum of both lanes
.Ldot1:
        cmp     %r13, %rax
        jge     .Ldot_done
        movsd   (%r14,%rax,8), %xmm1
        mulsd   (%rbx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        inc     %rax
        jmp     .Ldot1
.Ldot_done:
        movsd   %xmm0, (%rbp,%r10,8)    # tmp[i] = t

        # xmm7 = (t, t)
        movapd  %xmm0, %xmm7
        unpcklpd %xmm7, %xmm7

        # y[j] += A[i][j] * t for all j
        xor     %eax, %eax
.Lax2:
        cmp     %r11, %rax
        jge     .Lax_tail
        movupd  (%r14,%rax,8), %xmm1
        mulpd   %xmm7, %xmm1
        movupd  (%r15,%rax,8), %xmm2
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%r15,%rax,8)
        add     $2, %rax
        jmp     .Lax2
.Lax_tail:
        cmp     %r13, %rax
        jge     .Lax_done
        movsd   (%r14,%rax,8), %xmm1
        mulsd   %xmm7, %xmm1
        addsd   (%r15,%rax,8), %xmm1
        movsd   %xmm1, (%r15,%rax,8)
        inc     %rax
        jmp     .Lax_tail
.Lax_done:

        # advance row pointer by n*8 bytes
        mov     %r13, %rdx
        shl     $3, %rdx
        add     %rdx, %r14

        inc     %r10
        dec     %r12
        jmp     .Louter

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
