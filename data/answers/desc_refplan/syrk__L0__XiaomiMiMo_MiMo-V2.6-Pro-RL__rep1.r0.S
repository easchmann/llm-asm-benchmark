# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64: n -> rdi, m -> rsi, alpha -> xmm0, beta -> xmm1,
#                 C -> rdx, A -> rcx.
#
# Only the lower triangle (j <= i) of C is touched.

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx                    # rbx is callee-saved
        mov     %rsi, %rbx              # rbx = m
        and     $-4, %rbx               # rbx = m & ~3  (length of vector part)
        mov     %rdx, %r9               # r9  = pointer to row i of C
        mov     %rcx, %r8               # r8  = pointer to row i of A
        xor     %rdx, %rdx              # rdx = i = 0

.Li_loop:
        cmp     %rdi, %rdx              # i < n ?
        jge     .Ldone

        xor     %r11, %r11              # r11 = j = 0
        mov     %rcx, %r10              # r10 = pointer to row j of A (restarted)

.Lj_loop:
        cmp     %rdx, %r11              # j <= i ?  (lower triangle incl. diagonal)
        jg      .Li_next

        # ---- d = sum_{k<m} A[i][k] * A[j][k] -----------------------------
        vpxor   %ymm2, %ymm2, %ymm2     # 4-lane accumulator
        xor     %rax, %rax              # rax = k = 0

        test    %rbx, %rbx
        jz      .Lreduce                # m < 4: no vector part

.Lvec:
        vmovupd (%r8,%rax,8), %ymm3     # A[i][k..k+3]   (unaligned)
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        add     $4, %rax
        cmp     %rbx, %rax
        jl      .Lvec

.Lreduce:
        # sum the 4 lanes of ymm2 into both lanes of xmm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2     # [l0+l2, l1+l3]
        vshufpd $1, %xmm2, %xmm2, %xmm3 # [l1+l3, l0+l2]
        vaddpd  %xmm3, %xmm2, %xmm2     # [total, total]

        # scalar tail: k = rbx .. m-1
.Ltail:
        cmp     %rsi, %rax
        jge     .Lstore
        vmovsd  (%r8,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        inc     %rax
        jmp     .Ltail

        # ---- C[i][j] = beta * C[i][j] + alpha * d ------------------------
.Lstore:
        vmovsd  (%r9,%r11,8), %xmm3     # C[i][j]
        vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * d
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%r11,8)     # store back

        inc     %r11                    # j++
        lea     (%r10,%rsi,8), %r10     # next row of A for j
        jmp     .Lj_loop

.Li_next:
        lea     (%r9,%rdi,8), %r9       # next row of C (row length n)
        lea     (%r8,%rsi,8), %r8       # next row of A (row length m)
        inc     %rdx                    # i++
        jmp     .Li_loop

.Ldone:
        vzeroupper
        pop     %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
