    .text
    .globl heat3d

# heat3d(long tsteps, long n, double *A, double *B)
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12             # tsteps
    movq  %rsi, %rbp             # n
    movq  %rdx, %r13             # A
    movq  %rcx, %r14             # B

    # strides
    movq  %rbp, %rax
    shlq  $3, %rax
    movq  %rax, %r15             # r15 = n*8 (j stride)
    imulq %rbp, %rbp             # rbp = n*n
    shlq  $3, %rbp               # rbp = n*n*8 (i stride)

    # constants
    leaq  .Lconsts(%rip), %rax
    vbroadcastsd (%rax), %ymm8   # 0.25
    vbroadcastsd 8(%rax), %ymm9  # 0.125

.Ltime_loop:
    testq %r12, %r12
    jz    .Ldone

    # ---- Phase 1: B = f(A) ----
    movq  %r13, %rsi             # src = A
    movq  %r14, %rdi             # dst = B
    call  .Lcompute_phase

    # ---- Phase 2: A = f(B) ----
    movq  %r14, %rsi             # src = B
    movq  %r13, %rdi             # dst = A
    call  .Lcompute_phase

    decq  %r12
    jmp   .Ltime_loop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

# ------------------------------------------------
# .Lcompute_phase(rsi=src, rdi=dst)
# uses rbx = i stride (n*n*8), r15 = j stride (n*8), rbp = original n
# ymm8=0.25, ymm9=0.125
# ------------------------------------------------
.Lcompute_phase:
    pushq %rbx
    pushq %rbp
    pushq %r15
    pushq %rsi
    pushq %rdi

    # Compute n-2 into rbp (overwrite but we keep original in another reg)
    movq  %rbp, %rax
    sarq  $3, %rax               # since rbp = n*n*8, we want n-2 -> compute from original
    # Actually easier: at entry rbp = n*n*8, but we need n. Let's store original n elsewhere.
    # We'll use rbx as n-2.
    movq  %rbp, %rax
    shrq  $3, %rax               # n
    subq  $2, %rax               # n-2
    movq  %rax, %rbx             # rbx = n-2

    # Loop i from 1 to n-2
    movq  $1, %rcx               # i
.Li_loop:
    cmpq  %rbx, %rcx
    jg    .Lphase_done

    # loop j from 1 to n-2
    movq  $1, %rdx               # j
.Lj_loop:
    cmpq  %rbx, %rdx
    jg    .Lnext_i

    # compute base offset for (i,j): ((i*n + j)*n) *8
    # offset_i = (i * n) * n*8
    movq  %rcx, %r9
    imulq %rbp, %r9              # i * n*n*8  (since rbp = n*n*8)
    # offset_j = j * n*8
    movq  %rdx, %r10
    imulq %r15, %r10             # j * n*8
    addq  %r9, %r10              # total offset for (i,j)

    # pointer to A[i][j][k] = src + r10 + k*8
    # For vector loop, k from 1 to n-3 step 4
    movq  %rbx, %r11
    subq  $1, %r11               # n-3

    # vector loop
    movq  $1, %r8                # k
.Lk_loop_vec:
    cmpq  %r11, %r8
    jg    .Lk_rem_start

    # load A[i][j][k] .. k+3
    leaq  (%rsi,%r10), %rax      # base + offset
    shlq  $3, %r8                # k*8
    vmovupd (%rax,%r8), %ymm0    # current
    vmovupd -8(%rax,%r8), %ymm1  # k-1
    vmovupd 8(%rax,%r8), %ymm2   # k+1
    # i+1: base + offset_i
    movq  %r9, %r13
    addq  %r10, %r13
    addq  %rsi, %r13
    vmovupd (%r13,%r8), %ymm3    # i+1
    # i-1
    subq  %r9, %r13
    subq  %r15, %r13             # adjust to correct? Actually i-1 = -offset_i
    # we can compute separately
    # simpler: use base – rbp for i-1
    movq  %rsi, %rax
    addq  %r10, %rax
    subq  %rbp, %rax             # i-1
    vmovupd (%rax,%r8), %ymm4
    # j+1
    movq  %rsi, %rax
    addq  %r10, %rax
    addq  %r15, %rax
    vmovupd (%rax,%r8), %ymm5
    # j-1
    movq  %rsi, %rax
    addq  %r10, %rax
    subq  %r15, %rax
    vmovupd (%rax,%r8), %ymm6

    # compute: 0.25*cur + 0.125*(i+1+i-1+j+1+j-1+k+1+k-1)
    vaddpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm5, %ymm6, %ymm5
    vaddpd %ymm3, %ymm5, %ymm3
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm3, %ymm1, %ymm3
    vmulpd %ymm9, %ymm3, %ymm3
    vmulpd %ymm8, %ymm0, %ymm0
    vaddpd %ymm0, %ymm3, %ymm0

    # store to dest
    leaq  (%rdi,%r10), %rax
    vmovupd %ymm0, (%rax,%r8)

    shrq  $3, %r8                # back to k value
    addq  $4, %r8
    jmp   .Lk_loop_vec

.Lk_rem_start:
    # scalar remainder for k from n-2 (if needed)
    movq  %rbx, %r8              # n-2
.Lk_loop_scalar:
    cmpq  $1, %r8
    jl    .Lnext_j

    # compute scalar
    leaq  (%rsi,%r10), %rax
    shlq  $3, %r8                # k*8
    movsd (%rax,%r8), %xmm0      # cur
    movsd -8(%rax,%r8), %xmm1    # k-1
    movsd 8(%rax,%r8), %xmm2     # k+1
    # i+1
    movq  %rsi, %r9
    addq  %r10, %r9
    addq  %rbp, %r9
    movsd (%r9,%r8), %xmm3
    subq  %rbp, %r9
    subq  %rbp, %r9
    movsd (%r9,%r8), %xmm4       # i-1
    # j+1
    movq  %rsi, %r9
    addq  %r10, %r9
    addq  %r15, %r9
    movsd (%r9,%r8), %xmm5
    subq  %r15, %r9
    subq  %r15, %r9
    movsd (%r9,%r8), %xmm6

    # combine
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm1, %xmm2
    addsd %xmm6, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm0
    addsd %xmm0, %xmm2

    leaq  (%rdi,%r10), %rax
    movsd %xmm2, (%rax,%r8)

    shrq  $3, %r8                # back to k integer
    decq  %r8
    jmp   .Lk_loop_scalar

.Lnext_j:
    incq  %rdx
    jmp   .Lj_loop

.Lnext_i:
    incq  %rcx
    jmp   .Li_loop

.Lphase_done:
    popq  %rdi
    popq  %rsi
    popq  %r15
    popq  %rbp
    popq  %rbx
    ret

    .section .rodata
.Lconsts:
    .double 0.25
    .double 0.125
