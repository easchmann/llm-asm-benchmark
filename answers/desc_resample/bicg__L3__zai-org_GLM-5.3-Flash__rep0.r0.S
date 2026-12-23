# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s = A^T * r   (s has m elements)
# q = A   * p   (q has n elements)
# A is n x m, row-major: A[i*m + j]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX (256-bit) for the hot loops, scalar SSE-domain epilogues.

    .text
    .globl  bicg
    .type   bicg, @function

# Register assignment (SysV):
#   rdi = m            (kept)
#   rsi = n     -> rbx (row loop counter)
#   rdx = A     -> r12 (row base pointer, advanced by m*8 each row)
#   rcx = s     -> r13 (s base pointer)
#   r8  = q     -> r14 (q output cursor)
#   r9  = p     -> r15 (p base pointer)
#   stack+8 = r -> r10 (r cursor, advanced by 8 each row)
bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx              # n
    movq    %rdx, %r12              # A
    movq    %rcx, %r13              # s
    movq    %r8,  %r14              # q
    movq    %r9,  %r15              # p
    movq    48(%rsp), %r10          # r  (7th argument: entry rsp+8, rsp now -40)
    # rdi still holds m

    # ---------------- zero s[0 .. m) ----------------
    movq    %r13, %rdx
    movq    %rdi, %rcx
    xorl    %eax, %eax
.Lzero:
    movq    %rax, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lzero

    # ---------------- main loop over rows i = 0 .. n-1 ----------------
.Lrow:
    # ---- q[i] = sum_j A[i*m+j] * p[j] ----
    vpxor   %ymm0, %ymm0, %ymm0     # accumulator (4 doubles)
    movq    %rdi, %rcx              # j = m
    movq    %r15, %r11              # p cursor
    movq    %r12, %rdx              # A row cursor
.Ldot4:
    cmpq    $4, %rcx
    jb      .Ldot1
    vmovupd (%rdx), %ymm1           # A row, 4 doubles
    vmovupd (%r11), %ymm2           # p, 4 doubles
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rdx
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Ldot4
.Ldot1:
    testq   %rcx, %rcx
    jz      .Ldotdone
    vmovsd  (%rdx), %xmm1           # A[i*m+j]
    vmulsd  (%r11), %xmm1, %xmm1    # * p[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %r11
    decq    %rcx
    jnz     .Ldot1
.Ldotdone:
    # horizontal reduce ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # [a0+a2, a1+a3, ...]
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # total sum in lane 0
    vmovsd  %xmm0, (%r14)
    addq    $8, %r14                # next q element

    # ---- s[j] += r[i] * A[i*m+j], for j = 0 .. m-1 ----
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] in all lanes
    movq    %rdi, %rcx              # j = m
    movq    %r12, %rdx              # A row cursor (start of row)
    movq    %r13, %rax              # s cursor
.Ls4:
    cmpq    $4, %rcx
    jb      .Ls1
    vmovupd (%rax), %ymm1           # s[j..j+3]
    vmulpd  (%rdx), %ymm3, %ymm2    # r[i] * A row
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rdx
    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Ls4
.Ls1:
    testq   %rcx, %rcx
    jz      .Lsdone
    vmovsd  (%rax), %xmm1           # s[j]
    vmulsd  (%rdx), %xmm3, %xmm2    # r[i] * A[i*m+j]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rdx
    addq    $8, %rax
    decq    %rcx
    jnz     .Ls1
.Lsdone:
    addq    $8, %r10                # next r element
    leaq    (%r12,%rdi,8), %r12     # advance A to next row (m doubles)
    decq    %rbx
    jnz     .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   bicg, .-bicg
