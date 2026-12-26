# ---------------------------------------------------------------------------
# heat3d(tsteps, n, A, B) - double precision 3-D heat stencil, two sweeps per
# time step (A->B, then B->A).  Vectorized (4 doubles / iteration, AVX) along
# the contiguous k axis, with a scalar tail (0..3 elements) per row.
# Arithmetic follows the C expression ordering exactly:
#   dst = ((0.125*((ip1-2p)+im1) + 0.125*((jp1-2p)+jm1)) + 0.125*((kp1-2p)+km1)) + p
# ---------------------------------------------------------------------------

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rdi                  # save tsteps on the stack
    movq  %rsi, %rbx            # rbx = n
    movq  %rdx, %r12            # r12 = A   (first sweep: src)
    movq  %rcx, %r13            # r13 = B   (first sweep: dst)
    vmovupd .LC125(%rip), %ymm14        # ymm14 = 4 x 0.125
.Lt:
    movq  (%rsp), %rax
    testq %rax, %rax
    je    .Lmend
    subq  $1, %rax
    movq  %rax, (%rsp)          # one more time step
    call  .Lsweep               # r12 -> r13   (A -> B)
    movq  %r12, %rax            # swap src/dst
    movq  %r13, %r12
    movq  %rax, %r13
    call  .Lsweep               # r12 -> r13   (B -> A)
    movq  %r12, %rax            # swap back
    movq  %r13, %r12
    movq  %rax, %r13
    jmp   .Lt
.Lmend:
    vzeroupper
    popq  %rdi
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

# ---------------------------------------------------------------------------
# Internal helper .Lsweep: one full stencil sweep, dst(src).
#   entry : %r12 = src base, %r13 = dst base, %rbx = n
#   exit  : %rbx, %r12, %r13, %ymm14 preserved
#   scratch: rax rcx rdx rsi rdi r8 r9 r10 r11 rbp r14 r15 xmm0-7
# ---------------------------------------------------------------------------
    .p2align 4
.Lsweep:
    leaq  -1(%rbx), %r11        # r11 = n-1
    movq  %rbx, %rax
    imulq %rbx, %rax
    shlq  $3, %rax
    movq  %rax, %rdi            # rdi = n*n*8  (i-stride, bytes)
    movq  %rbx, %r10
    shlq  $3, %r10              # r10 = n*8    (j-stride, bytes)
    movq  $1, %r14              # i = 1
.Li:
    cmpq  %r11, %r14
    jge   .Lsd
    movq  %rdi, %rax
    imulq %r14, %rax            # rax = i*n*n
    addq  %r10, %rax            # ... + n   (j = 1)
    leaq  (%r12,%rax), %rsi     # rsi = &src[i][1][*]
    leaq  (%r13,%rax), %r8      # r8  = &dst[i][1][*]
    leaq  (%rsi,%r10), %r9      # r9  = &src[i][2][*]     (j+1 row)
    movq  %rsi, %rdx
    subq  %r10, %rdx            # rdx = &src[i][0][*]     (j-1 row)
    movq  %rsi, %rbp
    subq  %rdi, %rbp            # rbp = &src[i-1][1][*]   (i-1 row)
    movq  $1, %r15              # j = 1
.Lj:
    cmpq  %r11, %r15
    jge   .Li_next
    movq  $1, %rcx              # k = 1
.Lkv:                           # ---- 4-wide vector kernel over k ----
    leaq  3(%rcx), %rax
    cmpq  %r11, %rax            # k+3 <= n-2 ?
    jge   .Lkt
    leaq  (%rsi,%rdi), %rax     # &src[i+1][j][*]         (i+1 row)
    vmovupd (%rsi,%rcx,8), %ymm0        # p   (pivot)
    vmovupd -8(%rsi,%rcx,8), %ymm1      # k-1
    vmovupd 8(%rsi,%rcx,8), %ymm2       # k+1
    vmovupd (%r9,%rcx,8), %ymm3         # j+1
    vmovupd (%rdx,%rcx,8), %ymm4        # j-1
    vmovupd (%rbp,%rcx,8), %ymm5        # i-1
    vmovupd (%rax,%rcx,8), %ymm6        # i+1
    vaddpd  %ymm0, %ymm0, %ymm7         # 2*p (exact)
    # t1 = 0.125 * ((i+1) - 2p + (i-1))
    vsubpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm14, %ymm6, %ymm6
    # t2 = 0.125 * ((j+1) - 2p + (j-1))
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    # t3 = 0.125 * ((k+1) - 2p + (k-1))
    vsubpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    # result = ((t1 + t2) + t3) + p
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%r8,%rcx,8)
    addq  $4, %rcx
    jmp   .Lkv
.Lkt:                           # ---- scalar remainder (0..3 elements) ----
    cmpq  %r11, %rcx
    jge   .Lrow_done
    leaq  (%rsi,%rdi), %rax     # &src[i+1][j][*]
    vmovsd (%rsi,%rcx,8), %xmm0         # p
    vmovsd -8(%rsi,%rcx,8), %xmm1       # k-1
    vmovsd 8(%rsi,%rcx,8), %xmm2        # k+1
    vmovsd (%r9,%rcx,8), %xmm3          # j+1
    vmovsd (%rdx,%rcx,8), %xmm4         # j-1
    vmovsd (%rbp,%rcx,8), %xmm5         # i-1
    vmovsd (%rax,%rcx,8), %xmm6         # i+1
    vmovaps %xmm0, %xmm7        # save pivot
    vaddsd  %xmm0, %xmm0, %xmm0         # 2*p
    vsubsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm14, %xmm6, %xmm6
    vsubsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vsubsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r8,%rcx,8)
    incq  %rcx
    jmp   .Lkt
.Lrow_done:
    incq  %r15
    addq  %r10, %rsi            # advance all row pointers by one j row
    addq  %r10, %rdx
    addq  %r10, %r9
    addq  %r10, %rbp
    addq  %r10, %r8
    jmp   .Lj
.Li_next:
    incq  %r14
    jmp   .Li
.Lsd:
    ret

    .section .rodata
    .balign 32
.LC125:
    .double 0.125, 0.125, 0.125, 0.125

    .section .note.GNU-stack,"",@progbits
