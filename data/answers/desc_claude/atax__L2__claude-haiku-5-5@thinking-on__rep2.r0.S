# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes y = A^T (A x).
#   Phase 1: tmp[i] = dot(row i of A, x)                  for i in [0, m)
#   Phase 2: y[j]   = sum over i of A[i][j] * tmp[i]      for j in [0, n)
#
# System V arguments: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp.
# Uses AVX (ymm, 4 doubles per step) with a scalar tail. Unaligned loads
# and stores are used throughout, so no alignment is assumed. No FMA is
# used, so only AVX is required. No calls are made.

        .text
        .globl  atax
        .type   atax, @function

atax:
        push    %r12
        push    %r14

        # Common values
        mov     %rsi, %r14
        and     $-4, %r14               # r14 = n rounded down to multiple of 4
        mov     %rsi, %rax
        shl     $3, %rax                # rax = row stride in bytes (n*8)

        # ---------------- Phase 1: tmp = A * x ----------------
        xor     %r10, %r10              # i = 0
        mov     %rdx, %r11              # r11 = pointer to row i of A
.Lrow1:
        cmp     %rdi, %r10
        jge     .Lphase2
        vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
        xor     %r12, %r12              # j = 0
.Lk4:
        cmp     %r14, %r12
        jge     .Lk1prep
        vmovupd (%r11,%r12,8), %ymm1
        vmulpd  (%rcx,%r12,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %r12
        jmp     .Lk4
.Lk1prep:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # pairwise combine lanes
        vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = total of the 4 lanes
.Lk1:
        cmp     %rsi, %r12
        jge     .Lkdone
        vmovsd  (%r11,%r12,8), %xmm1
        vmulsd  (%rcx,%r12,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %r12
        jmp     .Lk1
.Lkdone:
        vmovsd  %xmm0, (%r9,%r10,8)     # tmp[i] = dot product
        add     %rax, %r11              # advance to next row
        inc     %r10
        jmp     .Lrow1

        # ---------------- Phase 2: y = A^T * tmp ----------------
.Lphase2:
        # Zero y[0..n-1]
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %r12, %r12
.Lz4:
        cmp     %r14, %r12
        jge     .Lz1
        vmovupd %ymm0, (%r8,%r12,8)
        add     $4, %r12
        jmp     .Lz4
.Lz1:
        cmp     %rsi, %r12
        jge     .Lp2start
        vmovsd  %xmm0, (%r8,%r12,8)
        inc     %r12
        jmp     .Lz1

.Lp2start:
        xor     %r10, %r10              # i = 0
        mov     %rdx, %r11              # r11 = pointer to row i of A
.Lrow2:
        cmp     %rdi, %r10
        jge     .Ldone
        vbroadcastsd (%r9,%r10,8), %ymm2    # ymm2 = tmp[i] in all lanes
        xor     %r12, %r12              # j = 0
.Lu4:
        cmp     %r14, %r12
        jge     .Lu1
        vmovupd (%r11,%r12,8), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  (%r8,%r12,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%r12,8)
        add     $4, %r12
        jmp     .Lu4
.Lu1:
        cmp     %rsi, %r12
        jge     .Lrownext
        vmovsd  (%r11,%r12,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  (%r8,%r12,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%r12,8)
        inc     %r12
        jmp     .Lu1
.Lrownext:
        add     %rax, %r11
        inc     %r10
        jmp     .Lrow2

.Ldone:
        vzeroupper
        pop     %r14
        pop     %r12
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
