# mm3: E = A*B (ni x nj), F = C*D (nj x nl), G = E*F (ni x nl)
# x86-64 Linux, System V ABI, GNU as (AT&T syntax). SSE2 scalar double math only.
# Makes no calls. Uses only callee-saved registers that it saves and restores.

        .text
        .globl  mm3
        .type   mm3, @function

# Local frame slots (offsets from %rsp after the prologue)
        .equ    S_NI, 0
        .equ    S_NJ, 8
        .equ    S_NK, 16
        .equ    S_NL, 24
        .equ    S_NM, 32
        .equ    S_E,  40
        .equ    S_A,  48
        .equ    S_B,  56
        .equ    S_F,  64
        .equ    S_C,  72
        .equ    S_D,  80
        .equ    S_G,  88
        .equ    FRAME, 96

# Generic row-major matrix multiply:
#   OUT[i][j] = sum_{k<K} X[i][k] * Y[k][j],  for i<M, j<N
# Inputs (fixed registers):
#   %r13 = M, %r14 = N, %r15 = K
#   %rbx = X, %rbp = Y, %r12 = OUT
#   %rcx = N*8 (row stride of Y in bytes)
# Clobbers: %r9, %r10, %r11, %rax, %rsi, %rdi, %xmm0-%xmm2
        .macro MATMUL
        xor     %r10, %r10              # i = 0
1:      cmp     %r13, %r10
        jge     5f
        xor     %r11, %r11              # j = 0
2:      cmp     %r14, %r11
        jge     4f
        xorpd   %xmm0, %xmm0            # acc = 0
        mov     %r10, %r9
        imul    %r15, %r9               # i*K
        lea     (%rbx,%r9,8), %rsi      # rsi -> X[i][0]
        lea     (%rbp,%r11,8), %rdi     # rdi -> Y[0][j]
        xor     %rax, %rax              # k = 0
3:      cmp     %r15, %rax
        jge     6f
        movsd   (%rsi,%rax,8), %xmm1    # X[i][k]
        movsd   (%rdi), %xmm2           # Y[k][j]
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0
        add     %rcx, %rdi              # next row of Y
        inc     %rax
        jmp     3b
6:      mov     %r10, %r9
        imul    %r14, %r9               # i*N
        add     %r11, %r9               # i*N + j
        movsd   %xmm0, (%r12,%r9,8)     # OUT[i][j] = acc
        inc     %r11
        jmp     2b
4:      inc     %r10
        jmp     1b
5:
        .endm

mm3:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME, %rsp

        # Save all arguments into the local frame.
        mov     %rdi, S_NI(%rsp)
        mov     %rsi, S_NJ(%rsp)
        mov     %rdx, S_NK(%rsp)
        mov     %rcx, S_NL(%rsp)
        mov     %r8,  S_NM(%rsp)
        mov     %r9,  S_E(%rsp)
        # Stack arguments: A at 152(%rsp), B at 160, F at 168,
        # C at 176, D at 184, G at 192 (after 6 pushes + 96 bytes).
        mov     152(%rsp), %rax
        mov     %rax, S_A(%rsp)
        mov     160(%rsp), %rax
        mov     %rax, S_B(%rsp)
        mov     168(%rsp), %rax
        mov     %rax, S_F(%rsp)
        mov     176(%rsp), %rax
        mov     %rax, S_C(%rsp)
        mov     184(%rsp), %rax
        mov     %rax, S_D(%rsp)
        mov     192(%rsp), %rax
        mov     %rax, S_G(%rsp)

        # Stage 1: E = A * B   (M=ni, N=nj, K=nk)
        mov     S_NI(%rsp), %r13
        mov     S_NJ(%rsp), %r14
        mov     S_NK(%rsp), %r15
        mov     S_A(%rsp),  %rbx
        mov     S_B(%rsp),  %rbp
        mov     S_E(%rsp),  %r12
        mov     %r14, %rcx
        shl     $3, %rcx
        MATMUL

        # Stage 2: F = C * D   (M=nj, N=nl, K=nm)
        mov     S_NJ(%rsp), %r13
        mov     S_NL(%rsp), %r14
        mov     S_NM(%rsp), %r15
        mov     S_C(%rsp),  %rbx
        mov     S_D(%rsp),  %rbp
        mov     S_F(%rsp),  %r12
        mov     %r14, %rcx
        shl     $3, %rcx
        MATMUL

        # Stage 3: G = E * F   (M=ni, N=nl, K=nj)
        mov     S_NI(%rsp), %r13
        mov     S_NL(%rsp), %r14
        mov     S_NJ(%rsp), %r15
        mov     S_E(%rsp),  %rbx
        mov     S_F(%rsp),  %rbp
        mov     S_G(%rsp),  %r12
        mov     %r14, %rcx
        shl     $3, %rcx
        MATMUL

        add     $FRAME, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
