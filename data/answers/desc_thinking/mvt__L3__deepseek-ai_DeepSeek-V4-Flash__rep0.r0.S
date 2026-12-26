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
        # This can be done in one pass over k

        vxorpd  %ymm0, %ymm0, %ymm0   # sum1 = 0 (for row i)
        vxorpd  %ymm1, %ymm1, %ymm1   # sum2 = 0 (for column i)

        xor     %ecx, %ecx            # k = 0
        mov     %r15, %rax            # A base
        imul    %r10, %rbx, %rdx      # i*n
        add     %rdx, %rax            # A + i*n

.Linner_loop:
        cmp     %r10, %rcx
        jge     .Linner_done

        # load A[i*n + k] and A[k*n + i]
        movsd   (%rax,%rcx,8), %xmm2      # A[i*n + k]
        vbroadcastsd %xmm2, %ymm2         # broadcast for possible use (but we'll do scalar)
        
        # but we'll just use scalar loads for simplicity, since vectorization would need more complex access

        # For A*y_1 part:
        movsd   (%rax,%rcx,8), %xmm3      # A[i][k]
        movsd   (%r13,%rcx,8), %xmm4      # y_1[k]
        mulsd   %xmm4, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0

        # For A^T*y_2 part: need A[k][i] = A[k*n + i]
        mov     %r15, %rdi
        mov     %rcx, %rsi
        imul    %r10, %rsi, %rsi          # k*n
        add     %rbx, %rsi                # + i
        movsd   (%rdi,%rsi,8), %xmm5      # A[k][i]
        movsd   (%r14,%rcx,8), %xmm6      # y_2[k]
        mulsd   %xmm6, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1

        inc     %rcx
        jmp     .Linner_loop

.Linner_done:
        # add sums to x1[i] and x2[i]
        movsd   (%r11,%rbx,8), %xmm7
        vaddsd  %xmm0, %xmm7, %xmm7
        movsd   %xmm7, (%r11,%rbx,8)

        movsd   (%r12,%rbx,8), %xmm8
        vaddsd  %xmm1, %xmm8, %xmm8
        movsd   %xmm8, (%r12,%rbx,8)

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
