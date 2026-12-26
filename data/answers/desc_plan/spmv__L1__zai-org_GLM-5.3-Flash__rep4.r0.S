# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product, y[i] = sum_k val[k]*x[col[k]].
# GNU assembler, AT&T syntax, System V AMD64, AVX2 (256-bit, no AVX-512).

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    # Callee-saved saves: rbx, rbp, r12, r13, r14, r15
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                  # keep 16-byte alignment in the body

    # Stack argument y sits at 8(%rsp) on entry;
    # after 6 pushes (48 bytes) + sub 8 -> 64(%rsp).
    mov  64(%rsp), %r14            # r14 = y (write pointer)

    # r15 = y + 8*nrows  (one past the end of y)
    mov  %rdi, %r15
    shl  $3, %r15
    add  %r14, %r15

    # Permanent register map
    mov  %rdx, %rbx                # rbx = rowptr (base, advances 8 per row)
    mov  %rcx, %r13                # r13 = col   (base, byte pointer)
    mov  %r8,  %rbp                # rbp = val   (base, byte pointer)
    mov  %r9,  %r12                # r12 = x     (base, byte pointer)
    # rsi (ncols) is not needed: x is only indexed via col[k], which the
    # caller guarantees to be valid column indices.

    # All-ones mask for the gather (materialize once)
    vpcmpeqq %ymm0, %ymm0, %ymm0

.Lrowloop:
    # ---- per-row setup ----
    mov  (%rbx),   %rax            # rax = k = rowptr[i]   (element index)
    mov  8(%rbx),  %r11            # r11 = rowptr[i+1]     (element index)
    vxorpd %ymm3, %ymm3, %ymm3     # ymm3: vector accumulator (4 doubles)
    vxorpd %xmm4, %xmm4, %xmm4     # xmm4: scalar accumulator (tail)

    # ---- Phase A: vector loop, 4 elements per iteration ----
    lea  4(%rax), %r10
    cmp  %r11, %r10
    ja   .Ltail
.Lvec:
    vmovups (%r13,%rax,8), %ymm5          # 4 qword column indices
    vpgatherqq (%r12,%ymm5,8), %ymm0, %ymm1   # gather x[col[k]] for 4 lanes
    vmovupd (%rbp,%rax,8), %ymm2          # 4 val[k] doubles
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    add  $4, %rax
    lea  4(%rax), %r10
    cmp  %r11, %r10
    jbe  .Lvec

    # ---- Phase B: scalar tail (0..3 elements, also handles short rows) ----
.Ltail:
    cmp  %rax, %r11
    jbe  .Lrowend
    mov  (%r13,%rax,8), %r10              # column index c = col[k]
    vmovsd (%r12,%r10,8), %xmm1           # x[c]
    vmovsd (%rbp,%rax,8), %xmm2           # val[k]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    inc  %rax
    jmp  .Ltail

.Lrowend:
    # ---- per-row epilogue: horizontal sum of ymm3 + scalar tail ----
    vextractf128 $1, %ymm3, %xmm2         # high 128-bit lane
    vaddpd  %xmm3, %xmm2, %xmm2           # lane-wise sum (2 doubles)
    vhaddpd %xmm2, %xmm2, %xmm3           # collapse to one double
    vaddsd  %xmm4, %xmm3, %xmm3           # add scalar tail
    vmovsd  %xmm3, (%r14)                 # y[i] = result
    add  $8, %r14
    add  $8, %rbx
    cmp  %r15, %r14
    jne  .Lrowloop

    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size spmv, .-spmv
