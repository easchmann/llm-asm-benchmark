        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbp
        mov     %rsp, %rbp
        and     $-32, %rsp
        sub     $32, %rsp
        movsd   %xmm0, (%rsp)       # alpha
        movsd   %xmm1, 8(%rsp)      # beta

        vbroadcastsd (%rsp), %ymm0  # alpha in all lanes
        vbroadcastsd 8(%rsp), %ymm1 # beta in all lanes

        # save callee-saved
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12          # n
        mov     %rsi, %r13          # m
        mov     %rdx, %r14          # C
        mov     %rcx, %r15          # A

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

        vpxor   %ymm3, %ymm3, %ymm3
        mov     %r13, %rcx                 # k counter = m
.L_k_loop:
        cmp     $4, %rcx
        jl      .L_k_tail
        vmovupd (%rdx), %ymm8
        vmovupd (%rsi), %ymm9
        vmulpd  %ymm8, %ymm9, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        add     $32, %rdx
        add     $32, %rsi
        sub     $4, %rcx
        jmp     .L_k_loop

.L_k_tail:
        test    %rcx, %rcx
        jz      .L_k_done
.L_k_tail_loop:
        vmovsd  (%rdx), %xmm8
        vmovsd  (%rsi), %xmm9
        vmulsd  %xmm8, %xmm9, %xmm10
        vaddsd  %xmm10, %xmm3, %xmm3
        add     $8, %rdx
        add     $8, %rsi
        dec     %rcx
        jnz     .L_k_tail_loop
.L_k_done:

        # horizontal sum of ymm3
        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vmovhlps %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm4     # dot in xmm4

        # C[i,j]
        mov     %r12, %rax
        imul    %rbx, %rax
        add     %r8, %rax
        lea     (%r14,%rax,8), %rdi

        vmulsd  %xmm4, %xmm0, %xmm4     # alpha*dot
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm5, %xmm1, %xmm5     # beta*C[i,j]
        vaddsd  %xmm4, %xmm5, %xmm6
        vmovsd  %xmm6, (%rdi)

        inc     %r8
        jmp     .L_j_loop

.L_j_done:
        inc     %rbx
        jmp     .L_i_loop

.L_done:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        leave
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
