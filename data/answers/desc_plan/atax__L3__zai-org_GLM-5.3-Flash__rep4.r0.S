# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
# Phase 2: y[j]   = sum_i tmp[i] * A[i*n+j]   (y zeroed first, then scaled row accumulation)
#
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses AVX (256-bit) only; no FMA, no AVX-512.

    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # keep rsp 16-byte aligned (6 pushes + return addr = 8 mod 16)

    # Argument spill (all live across both phases)
    mov %rsi, %rbx          # rbx = n
    mov %rdi, %rbp          # rbp = m
    mov %rdx, %r12          # r12 = A
    mov %rcx, %r13          # r13 = x
    mov %r8,  %r14          # r14 = y
    mov %r9,  %r15          # r15 = tmp

    # r9 = 8 * (n & ~3)  -> byte count of the full 4-element blocks in a row
    mov %rbx, %r9
    and $-4, %r9
    shl $3, %r9

# ----------------------------------------------------------------
# PHASE 1: tmp[i] = dot(A row i, x)
# ----------------------------------------------------------------
    mov %r12, %r10          # r10 = current row pointer into A
    mov %r15, %r11          # r11 = current tmp pointer
    mov %rbp, %r8           # r8  = row counter (m)

.Lp1_outer:
    vxorpd %ymm1, %ymm1, %ymm1      # vector accumulator
    xor %eax, %eax                  # byte offset within row

.Lp1_vec:
    cmp %r9, %rax
    jae .Lp1_tail
    vmovupd (%r10,%rax), %ymm0      # A[i][j..j+3]
    vmulpd (%r13,%rax), %ymm0, %ymm0  # * x[j..j+3]
    vaddpd %ymm0, %ymm1, %ymm1
    add $32, %rax
    jmp .Lp1_vec

.Lp1_tail:
    vxorpd %xmm3, %xmm3, %xmm3      # scalar tail accumulator
    mov %r9, %rcx
    shr $3, %rcx                    # rcx = floor(n/4)*4 (first tail element)

.Lp1_tail_loop:
    cmp %rbx, %rcx
    jae .Lp1_hadd
    vmovsd (%r10,%rcx,8), %xmm0
    vmulsd (%r13,%rcx,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3
    inc %rcx
    jmp .Lp1_tail_loop

.Lp1_hadd:
    # horizontal reduction of ymm1, then fold in scalar tail
    vextractf128 $1, %ymm1, %xmm4   # xmm4 = [a2, a3]
    vaddpd %xmm1, %xmm4, %xmm4      # xmm4 = [a0+a2, a1+a3]
    vunpckhpd %xmm4, %xmm4, %xmm0   # xmm0 = [a1+a3, a1+a3]
    vaddsd %xmm0, %xmm4, %xmm4      # total in low lane
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r11)            # tmp[i] = result

    mov %rbx, %rdx
    shl $3, %rdx
    add %rdx, %r10                  # next row of A
    add $8, %r11                    # next tmp element
    dec %r8
    jnz .Lp1_outer

# ----------------------------------------------------------------
# ZERO y (initial contents undefined)
# ----------------------------------------------------------------
    vxorpd %ymm3, %ymm3, %ymm3
    xor %eax, %eax

.Lz_vec:
    cmp %r9, %rax
    jae .Lz_tail
    vmovupd %ymm3, (%r14,%rax)
    add $32, %rax
    jmp .Lz_vec

.Lz_tail:
    mov %r9, %rcx
    shr $3, %rcx

.Lz_tail_loop:
    cmp %rbx, %rcx
    jae .Lz_done
    vmovsd %xmm3, (%r14,%rcx,8)
    inc %rcx
    jmp .Lz_tail_loop

.Lz_done:

# ----------------------------------------------------------------
# PHASE 2: y[j] += tmp[i] * A[i*n+j], done row-wise
# ----------------------------------------------------------------
    mov %r12, %r10          # r10 = current row pointer into A
    mov %r15, %r11          # r11 = current tmp pointer
    mov %rbp, %r8           # r8  = row counter (m)

.Lp2_outer:
    vbroadcastsd (%r11), %ymm2      # ymm2 = tmp[i]

    xor %eax, %eax

.Lp2_vec:
    cmp %r9, %rax
    jae .Lp2_tail
    vmovupd (%r10,%rax), %ymm0      # A[i][j..j+3]
    vmulpd %ymm2, %ymm0, %ymm0      # * tmp[i]
    vaddpd (%r14,%rax), %ymm0, %ymm0  # += y[j..j+3]
    vmovupd %ymm0, (%r14,%rax)      # store back
    add $32, %rax
    jmp .Lp2_vec

.Lp2_tail:
    mov %r9, %rcx
    shr $3, %rcx

.Lp2_tail_loop:
    cmp %rbx, %rcx
    jae .Lp2_next
    vmovsd (%r10,%rcx,8), %xmm0     # A[i][k]
    vmulsd %xmm2, %xmm0, %xmm0      # * tmp[i] (low lane of ymm2)
    vaddsd (%r14,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rcx,8)
    inc %rcx
    jmp .Lp2_tail_loop

.Lp2_next:
    mov %rbx, %rdx
    shl $3, %rdx
    add %rdx, %r10                  # next row of A
    add $8, %r11                    # next tmp element
    dec %r8
    jnz .Lp2_outer

    # Epilogue
    vzeroupper
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax
