        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # n
        mov     %rsi, %r13              # m
        mov     %rdx, %r14              # C  (5th argument on stack!)
        mov     %rcx, %r15              # A

        # alpha lives in xmm0, beta in xmm1 (both passed in registers)

        xor     %rbx, %rbx              # i = 0
.L_i_loop:
        cmp     %r12, %rbx
        jge     .L_done

        # A_i = A + i*m (computed once per row i)
        mov     %r13, %rax
        imul    %rbx, %rax
        lea     (%r15,%rax,8), %rdx     # ptrA_i

        xor     %r8, %r8                # j = 0
.L_j_loop:
        cmp     %rbx, %r8
        jg      .L_j_done

        # A_j = A + j*m
        mov     %r13, %rax
        imul    %r8, %rax
        lea     (%r15,%rax,8), %rsi     # ptrA_j

        # dot = A_i · A_j
        xorpd   %xmm3, %xmm3
        mov     %r13, %rcx              # k = m
        test    %rcx, %rcx
        jz      .L_k_done
.L_k_loop:
        movsd   (%rdx,%rcx,8-8), %xmm8   # A_i[k]  (offset computed below)
        movsd   (%rsi,%rcx,8-8), %xmm9   # A_j[k]
        mulsd   %xmm8, %xmm9
        addsd   %xmm9, %xmm3
        dec     %rcx
        jnz     .L_k_loop
.L_k_done:

        # addr = C + i*n + j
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
