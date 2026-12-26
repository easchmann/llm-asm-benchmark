        .text
        .globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp          # align stack

        mov     %rdi, %r10        # n
        mov     %rsi, %r11        # x1
        mov     %rdx, %r12        # x2
        mov     %rcx, %r13        # y_1
        mov     %r8, %r14         # y_2
        mov     %r9, %r15         # A

        xor     %ebx, %ebx        # i = 0

.Louter_loop:
        cmp     %r10, %rbx
        jge     .Ldone

        # compute row i of A * y_1  -> accumulate into x1[i]
        # and also column i of A^T * y_2 -> accumulate into x2[i]
        xorpd   %xmm0, %xmm0      # sum1 = 0.0 (for row i)
        xorpd   %xmm1, %xmm1      # sum2 = 0.0 (for column i)

        xor     %ecx, %ecx        # k = 0
        # row i base address: A + i*n
        mov     %rbx, %rax
        imul    %r10, %rax
        shl     $3, %rax          # multiply by 8 for double
        add     %r15, %rax        # row_ptr = A + i*n

.Linner_loop:
        cmp     %r10, %rcx
        jge     .Linner_done

        # For A*y_1 part: A[i][k] * y_1[k]
        movsd   (%rax,%rcx,8), %xmm2     # A[i*n + k]
        movsd   (%r13,%rcx,8), %xmm3     # y_1[k]
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0             # sum1 += A[i][k]*y_1[k]

        # For A^T*y_2 part: A[k][i] * y_2[k]
        # address = A + k*n + i
        mov     %rcx, %rdx
        imul    %r10, %rdx               # k*n
        add     %rbx, %rdx               # + i
        shl     $3, %rdx                 # multiply by 8
        movsd   (%r15,%rdx), %xmm4       # A[k*n + i]
        movsd   (%r14,%rcx,8), %xmm5     # y_2[k]
        mulsd   %xmm5, %xmm4
        addsd   %xmm4, %xmm1             # sum2 += A[k][i]*y_2[k]

        inc     %rcx
        jmp     .Linner_loop

.Linner_done:
        # add sums to x1[i] and x2[i]
        movsd   (%r11,%rbx,8), %xmm6
        addsd   %xmm0, %xmm6
        movsd   %xmm6, (%r11,%rbx,8)

        movsd   (%r12,%rbx,8), %xmm7
        addsd   %xmm1, %xmm7
        movsd   %xmm7, (%r12,%rbx,8)

        inc     %rbx
        jmp     .Louter_loop

.Ldone:
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
