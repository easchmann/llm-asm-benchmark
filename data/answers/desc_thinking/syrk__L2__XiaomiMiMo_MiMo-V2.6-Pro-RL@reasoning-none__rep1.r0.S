asm
        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbp
        mov     %rsp, %rbp

        # Align stack to 32 bytes (we were 8 mod 32 after call + push rbp)
        push    %rbx
        and     $-32, %rsp

        # Save callee-saved registers
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        # x28 (not callee-saved in SysV, skip)

        # Move arguments to callee-saved regs
        mov     %rdi, %r12          # n
        mov     %rsi, %r13          # m
        movlpd  %xmm0, -8(%rsp)     # save alpha
        movl    $1, %eax
        mov     %rax, -16(%rsp)     # placeholder
        movlpd  %xmm1, %xmm1        # beta already in xmm1
        mov     %rdx, %r14          # C
        mov     %rcx, %r15          # A

        # Save alpha and beta to stack (16-byte)
        sub     $32, %rsp
        movsd   %xmm0, (%rsp)       # alpha
        movsd   %xmm1, 8(%rsp)      # beta

        # Broadcast alpha to ymm0 (all lanes)
        vbroadcastsd (%rsp), %ymm0
        # Broadcast beta to ymm1
        vbroadcastsd 8(%rsp), %ymm1

        # Loop over rows i = 0 .. n-1
        xor     %rbx, %rbx          # i = 0
.L_i_loop:
        cmp     %r12, %rbx
        jge     .L_done

        # For each row i, iterate j = 0 .. i (lower triangle)
        xor     %r8, %r8            # j = 0
.L_j_loop:
        cmp     %rbx, %r8
        jg      .L_j_done

        # Compute dot = sum_{k=0}^{m-1} A[i*k..] * A[j*k..] -> A row i · row j
        # dot accumulated in ymm3 = zero
        vpxor   %ymm3, %ymm3, %ymm3

        # k loop, process 4 doubles at a time using AVX2
        mov     %r13, %r9           # m
        # Compute row pointers
        mov     %r13, %rax
        imul    %rbx, %rax          # i*m
        lea     (%r15, %rax, 8), %rdx  # ptrA_i = A + (i*m)*8
        mov     %r13, %rax
        imul    %r8, %rax           # j*m
        lea     (%r15, %rax, 8), %rsi  # ptrA_j

        mov     %r13, %rcx          # m counter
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
        # Handle remaining m % 4 elements using scalar double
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

        # Horizontal sum of ymm3 into scalar %xmm4
        vextractf128 $1, %ymm3, %xmm5   # upper 128
        vaddpd  %xmm5, %xmm3, %xmm3     # 128-bit add
        vmovhlps xmm3, xmm3, xmm5      # extract high pair
        vaddsd  %xmm5, %xmm3, %xmm4     # sum scalar

        # dot in xmm4 -> C[i,j] = alpha * dot + beta * C[i,j]
        # C[i,j] offset: (i*n + j)
        mov     %r12, %rax
        imul    %rbx, %rax             # i*n
        add     %r8, %rax              # i*n + j
        lea     (%r14, %rax, 8), %rdi  # ptrC_ij

        vmulsd  %xmm4, %xmm0, %xmm4    # alpha*dot  (xmm0 has alpha broadcast lower lane)
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm5, %xmm1, %xmm5    # beta*C[i,j] (xmm1 has beta)
        vaddsd  %xmm4, %xmm5, %xmm6
        vmovsd  %xmm6, (%rdi)

        inc     %r8
        jmp     .L_j_loop

.L_j_done:
        inc     %rbx
        jmp     .L_i_loop

.L_done:
        # Restore stack and callee-saved registers
        vzeroupper
        lea     -40(%rbp), %rsp    # point to before our pushes? need correct restore

        # Actually redo restore sequence:
        add     $32, %rsp          # pop the alpha/beta space (we had sub $32)
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        lea     -8(%rbp), %rsp
        pop     %rbx
        pop     %rbp
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
