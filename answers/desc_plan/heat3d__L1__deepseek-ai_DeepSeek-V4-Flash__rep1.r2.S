    .text
    .globl heat3d

# heat3d(long tsteps, long n, double *A, double *B)
# System V calling convention: rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12          # tsteps
    movq  %rsi, %rbp          # n
    movq  %rdx, %r13          # A
    movq  %rcx, %r14          # B

    # stride computations (in bytes)
    movq  %rbp, %rax
    shlq  $3, %rax
    movq  %rax, %r15          # r15 = n*8 (j stride)

    movq  %rbp, %rax
    imulq %rbp, %rax          # n*n
    shlq  $3, %rax
    movq  %rax, %rbx          # rbx = n*n*8 (i stride)

    # constants in ymm registers (ymm8 = 0.25, ymm9 = 0.125)
    leaq  .Lconsts(%rip), %rax
    vbroadcastsd (%rax), %ymm8
    vbroadcastsd 8(%rax), %ymm9

.Ltime_loop:
    testq %r12, %r12
    jz    .Ldone

    # ---- Phase 1: B = f(A) ----
    movq  %r13, %rsi          # src = A
    movq  %r14, %rdi          # dst = B
    call  .Lcompute_phase

    # ---- Phase 2: A = f(B) ----
    movq  %r14, %rsi          # src = B
    movq  %r13, %rdi          # dst = A
    call  .Lcompute_phase

    decq  %r12
    jmp   .Ltime_loop

.Ldone:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

# -------------------------------------------------------
# .Lcompute_phase(rsi = src, rdi = dst)
# assumes:
#   rbp = original n
#   r15 = n*8
#   rbx = n*n*8
#   ymm8 = 0.25, ymm9 = 0.125
# Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm7
# -------------------------------------------------------
.Lcompute_phase:
    # r10 = n-2 (interior indices: 1 .. n-2)
    movq  %rbp, %r10
    subq  $2, %r10

    # i loop from 1 to n-2
    movq  $1, %r8             # i
.Li_loop:
    cmpq  %r10, %r8
    jg    .Lphase_done

    # j loop from 1 to n-2
    movq  $1, %r9             # j
.Lj_loop:
    cmpq  %r10, %r9
    jg    .Lnext_i

    # compute base offset for (i,j):  ((i*n + j)*n)*8  = i*n*n*8 + j*n*8
    movq  %r8, %rax
    imulq %rbx, %rax          # i * (n*n*8)
    movq  %r9, %rcx
    imulq %r15, %rcx          # j * (n*8)
    addq  %rcx, %rax          # rax = base offset in bytes

    # --- vector part: k = 1 .. n-3  (step 4) ---
    movq  %r10, %r11          # n-2
    subq  $1, %r11            # n-3 (last k where k+3 <= n-2)
    movq  $1, %rdx            # k = 1

.Lk_vec:
    cmpq  %r11, %rdx
    jg    .Lk_rem_start

    # load all needed vectors relative to src base + offset + k*8
    leaq  (%rsi,%rax), %rcx   # base pointer for src
    leaq  (%rdx,%rdx,8), %r9  # ??? no – we want k*8, let's do it properly
    movq  %rdx, %r9
    shlq  $3, %r9             # r9 = k*8

    # current point A[i][j][k]
    vmovupd (%rcx,%r9), %ymm0
    # neighbours in k direction
    vmovupd -8(%rcx,%r9), %ymm1    # k-1
    vmovupd 8(%rcx,%r9), %ymm2     # k+1

    # i+1
    leaq  (%rax,%rbx), %r11   # rax + n*n*8
    leaq  (%rsi,%r11), %rcx
    vmovupd (%rcx,%r9), %ymm3

    # i-1
    movq  %rax, %r11
    subq  %rbx, %r11
    leaq  (%rsi,%r11), %rcx
    vmovupd (%rcx,%r9), %ymm4

    # j+1
    leaq  (%rax,%r15), %r11
    leaq  (%rsi,%r11), %rcx
    vmovupd (%rcx,%r9), %ymm5

    # j-1
    movq  %rax, %r11
    subq  %r15, %r11
    leaq  (%rsi,%r11), %rcx
    vmovupd (%rcx,%r9), %ymm6

    # compute: 0.25*cur + 0.125*(sum of six neighbours)
    vaddpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm5, %ymm6, %ymm5
    vaddpd %ymm3, %ymm5, %ymm3
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm3, %ymm1, %ymm3
    vmulpd %ymm9, %ymm3, %ymm3
    vmulpd %ymm8, %ymm0, %ymm0
    vaddpd %ymm0, %ymm3, %ymm0

    # store to dst
    leaq  (%rdi,%rax), %rcx
    vmovupd %ymm0, (%rcx,%r9)

    # move to next k
    addq  $4, %rdx
    jmp   .Lk_vec

.Lk_rem_start:
    # scalar remainder: k from n-2 down to 1, but avoid already-processed
    movq  %r10, %rdx          # k = n-2
    # We need to do scalar for k values not already covered by vector loop.
    # Given vector loop went up to n-3 inclusive (when n-3 >= 1), remainder is just
    # k = n-2.  But if n-3 < 1, we need all k from 1..n-2.
    cmpq  $1, %r11
    jge   .Lskip_all_scalar   # if n-3 >= 1, vector covered through n-3, only do n-2

    # scalar for all k from n-2 down to 1
    jmp   .Lk_scalar_entry

.Lskip_all_scalar:
    # only k = n-2 remains
    cmpq  %r10, %rdx
    jg    .Lnext_j
    # fall through to scalar for this one

.Lk_scalar_entry:
    # scalar loop: for k = rdx down to 1
.Lk_scalar:
    cmpq  $1, %rdx
    jl    .Lnext_j

    movq  %rdx, %rcx
    shlq  $3, %rcx            # k*8
    leaq  (%rsi,%rax), %r9    # base src + offset
    movsd (%r9,%rcx), %xmm0   # cur
    movsd -8(%r9,%rcx), %xmm1 # k-1 (valid if k>0)
    movsd 8(%r9,%rcx), %xmm2  # k+1 (valid if k<n)

    # i+1
    leaq  (%rax,%rbx), %r11
    leaq  (%rsi,%r11), %r9
    movsd (%r9,%rcx), %xmm3

    # i-1
    movq  %rax, %r11
    subq  %rbx, %r11
    leaq  (%rsi,%r11), %r9
    movsd (%r9,%rcx), %xmm4

    # j+1
    leaq  (%rax,%r15), %r11
    leaq  (%rsi,%r11), %r9
    movsd (%r9,%rcx), %xmm5

    # j-1
    movq  %rax, %r11
    subq  %r15, %r11
    leaq  (%rsi,%r11), %r9
    movsd (%r9,%rcx), %xmm6

    # combine
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm1, %xmm2
    addsd %xmm6, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm0
    addsd %xmm0, %xmm2

    leaq  (%rdi,%rax), %r9
    movsd %xmm2, (%r9,%rcx)

    decq  %rdx
    jmp   .Lk_scalar

.Lnext_j:
    incq  %r9
    jmp   .Lj_loop

.Lnext_i:
    incq  %r8
    jmp   .Li_loop

.Lphase_done:
    ret

    .section .rodata
.Lconsts:
    .double 0.25
    .double 0.125
