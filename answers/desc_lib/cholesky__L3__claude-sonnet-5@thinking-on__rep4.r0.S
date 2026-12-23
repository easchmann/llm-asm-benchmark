        .text
        .globl cholesky
        .type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
# Cholesky-Banachiewicz algorithm, scalar double (SSE2).
cholesky:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r15          # r15 = n
        mov     %rsi, %r14          # r14 = A

        xor     %r12, %r12          # i = 0

outer_i:
        cmp     %r15, %r12
        jge     done_ok

        xor     %r13, %r13          # j = 0

outer_j:
        cmp     %r12, %r13
        jg      next_i              # if j > i, move to next i

        # compute address of A[i*n+j] and load into xmm0
        mov     %r12, %rax
        imul    %r15, %rax
        add     %r13, %rax
        lea     (%r14,%rax,8), %rbx
        movsd   (%rbx), %xmm0

        xor     %r10, %r10          # k = 0

inner_k:
        cmp     %r13, %r10
        jge     end_k

        # A[i*n+k]
        mov     %r12, %rax
        imul    %r15, %rax
        add     %r10, %rax
        movsd   (%r14,%rax,8), %xmm1

        # A[j*n+k]
        mov     %r13, %rax
        imul    %r15, %rax
        add     %r10, %rax
        movsd   (%r14,%rax,8), %xmm2

        mulsd   %xmm2, %xmm1
        subsd   %xmm1, %xmm0

        inc     %r10
        jmp     inner_k

end_k:
        cmp     %r13, %r12
        je      diag_case

        # off-diagonal: A[i][j] = sum / A[j][j]
        mov     %r13, %rax
        imul    %r15, %rax
        add     %r13, %rax
        movsd   (%r14,%rax,8), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, (%rbx)
        jmp     next_j

diag_case:
        xorpd   %xmm1, %xmm1
        comisd  %xmm1, %xmm0
        jbe     fail
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (%rbx)

next_j:
        inc     %r13
        jmp     outer_j

next_i:
        inc     %r12
        jmp     outer_i

done_ok:
        xor     %eax, %eax
        jmp     epilogue

fail:
        lea     1(%r12), %rax

epilogue:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size cholesky, .-cholesky
