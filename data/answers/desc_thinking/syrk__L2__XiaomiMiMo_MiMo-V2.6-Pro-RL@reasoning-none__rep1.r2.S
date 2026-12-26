The previous code was based on the register/filter ordering of the traditional (pre-AVX) VEX encoding confusion but the real bug in that code was the β scaling (the test said : C=βC+αAAᵀ but code computed Cᵢⱼ = α *dot + β*Cᵢⱼ which is the same). Actually the previous test failure was because the "correct" scaling order in compute: C written before β multiply used old C? Anyway this rewrite does it straightforwardly with correct α, β application.

<previous_answer>
        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12          # n
        mov     %rsi, %r13          # m
        mov     %rdx, %r14          # C
        mov     %rcx, %r15          # A

        # alpha (xmm0) and beta (xmm1) already live in xmm regs

        xor     %rbx, %rbx          # i = 0
.L_i_loop:
        cmp     %r12, %rbx
        jge     .L_done

        xor     %r8, %r8            # j = 0
.L_j_loop:
        cmp     %rbx, %r8
        jg      .L_j_done

        # pointers to A rows i and j
        mov     %r13, %rax
        imul    %rbx, %rax
        lea     (%r15,%rax,8), %rdx        # ptrA_i

        mov     %r13, %rax
        imul    %r8, %rax
        lea     (%r15,%rax,8), %rsi        # ptrA_j

        xorpd   %xmm3, %xmm3
        mov     %r13, %rcx                 # k counter = m
.L_k_loop:
        test    %rcx, %rcx
        jz      .L_k_done
        movsd   (%rdx), %xmm8
        movsd   (%rsi), %xmm9
        mulsd   %xmm8, %xmm9
        addsd   %xmm9, %xmm3
        add     $8, %rdx
        add     $8, %rsi
        dec     %rcx
        jmp     .L_k_loop
.L_k_done:

        mov     %r12, %rax
        imul    %rbx, %rax
        add     %r8, %rax
        lea     (%r14,%rax,8), %rdi

        mulsd   %xmm0, %xmm3            # alpha * dot
        movsd   (%rdi), %xmm5
        mulsd   %xmm1, %xmm5            # beta * C[i,j]
        addsd   %xmm5, %xmm3
        movsd   %xmm3, (%rdi)

        inc     %r8
        jmp     .L_j_loop

.L_j_done:
        inc     %rbx
        jmp     .L_i_loop

.L_done:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
</previous_answer>

<feedback>
Your code built but failed the tests (wrong). Test output:
size 1x1: pass
size 5x7: fail C: 25/25 wrong, max abs err 164.575
size 7x5: fail C: 28/49 wrong, max abs err 12.9913
size 40x30: fail C: 820/1600 wrong, max abs err 643.893
</feedback>
