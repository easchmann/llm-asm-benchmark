# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]
#   x2[i] += sum_j A[j*n + i] * y_2[j]
#
# Register use on entry (System V): rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
# Uses SSE2 only (packed doubles, two lanes), with a scalar tail for odd n.

        .text
        .globl  mvt
        .type   mvt, @function

mvt:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r14              # r14 = n
        mov     %rsi, %r12              # r12 = x1
        mov     %rdx, %r13              # r13 = x2
        mov     %rcx, %r15              # r15 = y_1
        mov     %r8,  %rbx              # rbx = y_2
        mov     %r9,  %rbp              # rbp = A

        mov     %r14, %r10              # r10 = n & ~1 (vector loop bound)
        and     $-2, %r10

        mov     %r14, %r11              # r11 = n * 8 (row stride in bytes)
        shl     $3, %r11

# ---------------------------------------------------------------
# Part 1: x1 += A * y_1   (row-wise dot products)
# ---------------------------------------------------------------
        xor     %eax, %eax              # i = 0
        mov     %rbp, %rdi              # rdi = pointer to row i of A
.Lrow:
        cmp     %r14, %rax
        jge     .Lrow_done

        xorpd   %xmm0, %xmm0            # packed accumulator
        xor     %ecx, %ecx              # j = 0
.Ljv:
        cmp     %r10, %rcx
        jge     .Ljt
        movupd  (%rdi,%rcx,8), %xmm2    # A[i][j..j+1]
        movupd  (%r15,%rcx,8), %xmm3    # y_1[j..j+1]
        mulpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        add     $2, %rcx
        jmp     .Ljv
.Ljt:
        # horizontal sum of xmm0 into low lane
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1
        addsd   %xmm1, %xmm0

        cmp     %r14, %rcx              # scalar tail
        jge     .Lstore1
        movsd   (%rdi,%rcx,8), %xmm2
        mulsd   (%r15,%rcx,8), %xmm2
        addsd   %xmm2, %xmm0
.Lstore1:
        addsd   (%r12,%rax,8), %xmm0
        movsd   %xmm0, (%r12,%rax,8)

        add     %r11, %rdi              # next row
        inc     %rax
        jmp     .Lrow
.Lrow_done:

# ---------------------------------------------------------------
# Part 2: x2 += A^T * y_2   (row j of A scaled by y_2[j] added to x2)
# ---------------------------------------------------------------
        xor     %eax, %eax              # j = 0
        mov     %rbp, %rdi              # rdi = pointer to row j of A
.Lcol:
        cmp     %r14, %rax
        jge     .Lcol_done

        movsd   (%rbx,%rax,8), %xmm1    # xmm1 = y_2[j] broadcast to both lanes
        unpcklpd %xmm1, %xmm1

        xor     %ecx, %ecx              # i = 0
.Liv:
        cmp     %r10, %rcx
        jge     .Lit
        movupd  (%rdi,%rcx,8), %xmm2    # A[j][i..i+1]
        mulpd   %xmm1, %xmm2
        movupd  (%r13,%rcx,8), %xmm3    # x2[i..i+1]
        addpd   %xmm3, %xmm2
        movupd  %xmm2, (%r13,%rcx,8)
        add     $2, %rcx
        jmp     .Liv
.Lit:
        cmp     %r14, %rcx              # scalar tail
        jge     .Lnext
        movsd   (%rdi,%rcx,8), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   (%r13,%rcx,8), %xmm2
        movsd   %xmm2, (%r13,%rcx,8)
.Lnext:
        add     %r11, %rdi
        inc     %rax
        jmp     .Lcol
.Lcol_done:

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
