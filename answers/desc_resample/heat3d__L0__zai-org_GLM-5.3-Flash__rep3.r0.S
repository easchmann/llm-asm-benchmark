# void heat3d(long tsteps, long n, double *A, double *B)
#
# Stencil recomputed as (per the original expression order, per element):
#   t1 = 0.125*(A[i+1] - 2*c + A[i-1])
#   t2 = 0.125*(A[j+1] - 2*c + A[j-1])
#   t3 = 0.125*(A[k+1] - 2*c + A[k-1])
#   B  = ((t1 + t2) + t3) + c
# Vectorized 2 doubles (SSE2) along k; odd remainder handled by a scalar tail.
#
# Register map (inside a pass):
#   rdi = tsteps  rsi = n  rdx = A  rcx = B   (preserved across whole function)
#   r10 = n, r11 = planebytes (n*n*8), rbp = rowbytes (n*8)
#   rbx = i counter, r14 = j counter, r15 = vector pair counter
#   r12 = src center row ptr, r13 = dst center row ptr
#   r8  = src (i-1)-plane row ptr, r9 = src (j-1)-row ptr
#   xmm7 = {0.125,0.125}, xmm8 = {2.0,2.0}

    .text
    .globl heat3d
    .type  heat3d, @function

    .section .rodata
    .align 16
.Lc2:
    .double 2.0, 2.0
.Lc125:
    .double 0.125, 0.125

    .text

# PASS src, dst : one full update dst(i,j,k) = stencil(src), interior only.
.macro PASS src, dst
    movq  %rsi, %r10            # r10 = n
    movq  %rsi, %rbp
    shlq  $3, %rbp              # rbp = rowbytes = n*8
    movq  %rsi, %r11
    imulq %rsi, %r11
    shlq  $3, %r11              # r11 = planebytes = n*n*8
    movq  $1, %rbx              # i = 1
.Li\@:
    leaq  -1(%r10), %rax        # n - 1
    cmpq  %rax, %rbx
    jae   .Lend_i\@             # i >= n-1 -> done
    movq  %rbx, %rax
    imulq %r11, %rax            # i * planebytes
    leaq  (\src,%rax), %r12
    addq  %rbp, %r12            # + 1 row (j=1)
    addq  $8, %r12              # + element (k=1): src center ptr
    leaq  (\dst,%rax), %r13
    addq  %rbp, %r13
    addq  $8, %r13              # dst center ptr
    movq  $1, %r14              # j = 1
.Lj\@:
    leaq  -1(%r10), %rax
    cmpq  %rax, %r14
    jae   .Lend_j\@             # j >= n-1 -> next plane
    movq  %r12, %r8
    subq  %r11, %r8             # (i-1)-plane row start, k=1
    movq  %r12, %r9
    subq  %rbp, %r9             # (j-1)-row start, k=1
    movq  %r10, %r15
    subq  $2, %r15              # m = n-2 interior elements
    shrq  $1, %r15              # nv = m/2 vector pairs
    testq %r15, %r15
    jz    .Ltail\@
.Lkv\@:
    # ---- vector body: elements (k, k+1) ----
    movupd (%r12), %xmm0        # c
    movapd %xmm0, %xmm2
    mulpd  %xmm8, %xmm2         # 2c
    movupd (%r12,%r11), %xmm1   # A[i+1]
    subpd  %xmm2, %xmm1
    movupd (%r8), %xmm4         # A[i-1]
    addpd  %xmm4, %xmm1
    mulpd  %xmm7, %xmm1         # t1
    movupd (%r12,%rbp), %xmm3   # A[j+1]
    subpd  %xmm2, %xmm3
    movupd (%r9), %xmm4         # A[j-1]
    addpd  %xmm4, %xmm3
    mulpd  %xmm7, %xmm3         # t2
    movupd 8(%r12), %xmm5       # A[k+1]
    subpd  %xmm2, %xmm5
    movupd -8(%r12), %xmm6      # A[k-1]
    addpd  %xmm6, %xmm5
    mulpd  %xmm7, %xmm5         # t3
    addpd  %xmm3, %xmm1
    addpd  %xmm5, %xmm1
    addpd  %xmm0, %xmm1
    movupd %xmm1, (%r13)
    addq   $16, %r12
    addq   $16, %r13
    addq   $16, %r8
    addq   $16, %r9
    decq   %r15
    jnz    .Lkv\@
.Ltail\@:
    testq $1, %r10              # n odd -> m odd -> one scalar element left
    jz    .Lnotail\@
    # ---- scalar body: element k ----
    movsd  (%r12), %xmm0        # c
    movapd %xmm0, %xmm2
    mulsd  %xmm8, %xmm2         # 2c
    movsd  (%r12,%r11), %xmm1   # A[i+1]
    subsd  %xmm2, %xmm1
    movsd  (%r8), %xmm4         # A[i-1]
    addsd  %xmm4, %xmm1
    mulsd  %xmm7, %xmm1         # t1
    movsd  (%r12,%rbp), %xmm3   # A[j+1]
    subsd  %xmm2, %xmm3
    movsd  (%r9), %xmm4         # A[j-1]
    addsd  %xmm4, %xmm3
    mulsd  %xmm7, %xmm3         # t2
    movsd  8(%r12), %xmm5       # A[k+1]
    subsd  %xmm2, %xmm5
    movsd  -8(%r12), %xmm6      # A[k-1]
    addsd  %xmm6, %xmm5
    mulsd  %xmm7, %xmm5         # t3
    addsd  %xmm3, %xmm1
    addsd  %xmm5, %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r13)
    addq   $8, %r12
    addq   $8, %r13
    addq   $8, %r8
    addq   $8, %r9
.Lnotail\@:
    # advance to next row start: walked (n-2)*8 = rowbytes-16 so far
    addq  $16, %r12
    addq  $16, %r13
    incq  %r14
    jmp   .Lj\@
.Lend_j\@:
    incq  %rbx
    jmp   .Li\@
.Lend_i\@:
.endm

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movapd .Lc2(%rip), %xmm8    # {2.0, 2.0}
    movapd .Lc125(%rip), %xmm7  # {0.125, 0.125}

.Ltime:
    PASS %rdx, %rcx             # B <- stencil(A)
    PASS %rcx, %rdx             # A <- stencil(B)
    decq %rdi
    jnz  .Ltime

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size heat3d, .-heat3d
