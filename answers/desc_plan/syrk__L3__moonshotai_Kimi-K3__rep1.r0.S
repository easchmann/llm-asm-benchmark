# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64:
#   n = rdi, m = rsi, alpha = xmm0, beta = xmm1, C = rdx, A = rcx
#
# Computes C(i,j) = alpha * dot(A(i,:), A(j,:)) + beta * C(i,j)
# for 0 <= j <= i < n (lower triangle incl. diagonal only).
#
# Register allocation after prologue:
#   rbx = n,            rbp = n*8 (C row stride bytes)
#   r12 = m,            r15 = m*8 (A row stride bytes)
#   r13 = C base,       r14 = A base
#   ymm14 = alpha x4,   ymm15 = beta x4
#   rdi = i,            rsi = j
#   r8  = &A(i,0),      r9 = &C(i,0),    r10 = &A(j,0)
#   r11 = k byte offset
#   rdx = floor(m/8)*64 (8-wide k bound), rcx = floor(m/4)*32 (4-wide k bound)
#   rax = scratch, ymm0/ymm1 = dot accumulators, ymm2/ymm3 = load temporaries

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              # n
        mov     %rsi, %r12              # m
        mov     %rdx, %r13              # C
        mov     %rcx, %r14              # A
        lea     (,%rsi,8), %r15         # m*8
        lea     (,%rdi,8), %rbp         # n*8

        vbroadcastsd    %xmm0, %ymm14   # alpha
        vbroadcastsd    %xmm1, %ymm15   # beta

        mov     %r15, %rdx
        and     $-64, %rdx              # floor(m/8)*64 : bound for 8-wide k loop
        mov     %r15, %rcx
        and     $-32, %rcx              # floor(m/4)*32 : bound for one 4-wide step

        xor     %edi, %edi              # i = 0
        mov     %r14, %r8               # pAi = &A(0,0)
        mov     %r13, %r9               # pCrow = &C(0,0)

.Li_loop:
        cmp     %rbx, %rdi
        jge     .Li_done
        mov     %r14, %r10              # pAj = &A(0,0)
        xor     %esi, %esi              # j = 0

.Lj_loop:
        cmp     %rdi, %rsi              # while (j <= i)
        jg      .Lj_done

        # dot product of A(i,:) and A(j,:), m doubles
        xor     %r11d, %r11d            # koff = 0
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

.Lk8_loop:                              # 8 doubles per iteration, 2 accumulators
        cmp     %rdx, %r11
        jge     .Lk8_done
        vmovupd (%r8,%r11), %ymm2
        vfmadd231pd (%r10,%r11), %ymm2, %ymm0
        vmovupd 32(%r8,%r11), %ymm3
        vfmadd231pd 32(%r10,%r11), %ymm3, %ymm1
        add     $64, %r11
        jmp     .Lk8_loop
.Lk8_done:

        cmp     %rcx, %r11              # optional single 4-double step
        jge     .Lk4_done
        vmovupd (%r8,%r11), %ymm2
        vfmadd231pd (%r10,%r11), %ymm2, %ymm0
        add     $32, %r11
.Lk4_done:

        # horizontal reduction of ymm1+ymm0 into scalar xmm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # dot so far (low 64 bits)

.Lk1_loop:                              # scalar tail, at most 3 elements
        cmp     %r15, %r11
        jge     .Lk1_done
        vmovsd  (%r8,%r11), %xmm2
        vfmadd231sd (%r10,%r11), %xmm2, %xmm0
        add     $8, %r11
        jmp     .Lk1_loop
.Lk1_done:

        # C(i,j) = alpha * dot + beta * C(i,j)
        vmulsd  (%r9,%rsi,8), %xmm15, %xmm3     # xmm3 = beta * old C
        vfmadd231sd %xmm14, %xmm0, %xmm3        # xmm3 += alpha * dot
        vmovsd  %xmm3, (%r9,%rsi,8)

        add     %r15, %r10              # pAj += m*8
        inc     %rsi                    # j++
        jmp     .Lj_loop
.Lj_done:

        add     %r15, %r8               # pAi += m*8
        add     %rbp, %r9               # pCrow += n*8
        inc     %rdi                    # i++
        jmp     .Li_loop
.Li_done:

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
