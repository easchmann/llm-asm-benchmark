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
        mov     %rdx, %r14              # C
        mov     %rcx, %r15              # A

        # alpha in xmm0, beta in xmm1; keep in callee-saved regs
        movq    %xmm0, %rbx             # alpha
        movq    %xmm1, %rdi             # beta (scratch; overwritten later)

        xor     %r10, %r10              # i = 0
.Li_loop:
        cmp     %r12, %r10
        jge     .L_done

        # A_i = A + i*m
        mov     %r13, %r8
        imul    %r10, %r8
        lea     (%r15,%r8,8), %r11      # ptrA_i

        xor     %r9, %r9                # j = 0
.Lj_loop:
        cmp     %r10, %r9
        jg      .Lj_done

        # A_j = A + j*m
        mov     %r13, %r8
        imul    %r9, %r8
        lea     (%r15,%r8,8), %rsi      # ptrA_j

        # dot = A_i · A_j
        xorpd   %xmm3, %xmm3
        mov     %r13, %rcx              # k = m
        test    %rcx, %rcx
        jz      .Lk_done
.Lk_loop:
        movsd   -8(%r11,%rcx,8), %xmm8  # A_i[k]
        movsd   -8(%rsi,%rcx,8), %xmm9  # A_j[k]
        mulsd   %xmm8, %xmm9
        addsd   %xmm9, %xmm3
        dec     %rcx
        jnz     .Lk_loop
.Lk_done:

        # C_ij offset = i*n + j
        mov     %r12, %r8
        imul    %r10, %r8
        add     %r9, %r8
        lea     (%r14,%r8,8), %rsi      # &C[i,j]

        movq    %rbx, %xmm0             # alpha
        movq    %rdi, %xmm1             # beta
        mulsd   %xmm0, %xmm3            # alpha * dot
        movsd   (%rsi), %xmm5
        mulsd   %xmm1, %xmm5            # beta * C[i,j]
        addsd   %xmm5, %xmm3
        movsd   %xmm3, (%rsi)

        inc     %r9
        jmp     .Lj_loop

.Lj_done:
        inc     %r10
        jmp     .Li_loop

.L_done:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
