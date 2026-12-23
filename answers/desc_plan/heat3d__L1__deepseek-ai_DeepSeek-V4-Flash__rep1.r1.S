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

    # constants in ymm registers
    leaq  .Lconsts(%rip), %rax
    vbroadcastsd (%rax), %ymm8   # 0.25
    vbroadcastsd 8(%rax), %ymm9  # 0.125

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
# no callee-saved registers used inside except rax,rcx,rdx,r8-r11,ymm0-7
# -------------------------------------------------------
.Lcompute_phase:
    # store original n locally (use rcx for loop counters)
    movq  %rbp, %rcx          # n
    subq  $2, %rcx            # n-2  (number of interior indices, max index value)
    movq  %rcx, %r10          # r10 = n-2 (loop limit for i,j)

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

    # compute base offset in bytes for (i,j): ((i*n + j)*n) * 8
    # offset = i*n*n*8 + j*n*8
    movq  %r8, %rax
    imulq %rbx, %rax          # i * (n*n*8)
    movq  %r9, %rcx
    imulq %r15, %rcx          # j * (n*8)
    addq  %rcx, %rax          # rax = base offset for (i,j)

    # pointer to current element (src + rax + k*8)
    # uses r11 = k counter

    # ---- vector part: k from 1 to n-3 step 4 ----
    movq  %r10, %r11          # n-2
    subq  $1, %r11            # n-3  (last k with k+3 <= n-2)

    movq  $1, %rdx            # k = 1
.Lk_vec:
    cmpq  %r11, %rdx
    jg    .Lk_rem

    # load all needed vectors relative to src base + offset
    leaq  (%rsi,%rax), %rcx   # base pointer
    shlq  $3, %rdx            # k*8
    vmovupd (%rcx,%rdx), %ymm0          # A[i][j][k]
    vmovupd -8(%rcx,%rdx), %ymm1        # A[i][j][k-1]
    vmovupd 8(%rcx,%rdx), %ymm2         # A[i][j][k+1]

    # i+1: src + offset + i_stride
    movq  %rax, %rdi_tmp
    addq  %rbx, %rdi_tmp
    leaq  (%rsi,%rdi_tmp), %rcx
    vmovupd (%rcx,%rdx), %ymm3          # A[i+1][j][k]

    # i-1: src + offset - i_stride
    movq  %rax, %rdi_tmp
    subq  %rbx, %rdi_tmp
    leaq  (%rsi,%rdi_tmp), %rcx
    vmovupd (%rcx,%rdx), %ymm4          # A[i-1][j][k]

    # j+1: src + offset + j_stride
    movq  %rax, %rdi_tmp
    addq  %r15, %rdi_tmp
    leaq  (%rsi,%rdi_tmp), %rcx
    vmovupd (%rcx,%rdx), %ymm5          # A[i][j+1][k]

    # j-1: src + offset - j_stride
    movq  %rax, %rdi_tmp
    subq  %r15, %rdi_tmp
    leaq  (%rsi,%rdi_tmp), %rcx
    vmovupd (%rcx,%rdx), %ymm6          # A[i][j-1][k]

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
    vmovupd %ymm0, (%rcx,%rdx)

    # move to next k (careful: rdx currently = k*8)
    shrq  $3, %rdx
    addq  $4, %rdx
    jmp   .Lk_vec

.Lk_rem:
    # scalar remainder: k from max(n-3+1,1) to n-2
    movq  %r10, %rdx          # n-2 (since we need k up to n-2)
    # ensure we only do scalar for k >= 1
    cmpq  $1, %rdx
    jl    .Lnext_j

.Lk_scalar:
    # compute scalar for current k (rdx is index)
    movq  %rdx, %rcx
    shlq  $3, %rcx            # k*8
    leaq  (%rsi,%rax), %r9    # base src + offset
    movsd (%r9,%rcx), %xmm0   # cur
    movsd -8(%r9,%rcx), %xmm1 # k-1
    movsd 8(%r9,%rcx), %xmm2  # k+1

    # i+1
    movq  %rax, %rdi_tmp
    addq  %rbx, %rdi_tmp
    leaq  (%rsi,%rdi_tmp), %r9
    movsd (%r9,%rcx), %xmm3
    # i-1
    movq  %rax, %rdi_tmp
    subq  %rbx, %rdi_tmp
    leaq  (%rsi,%rdi_tmp), %r9
    movsd (%r9,%rcx), %xmm4
    # j+1
    movq  %rax, %rdi_tmp
    addq  %r15, %rdi_tmp
    leaq  (%rsi,%rdi_tmp), %r9
    movsd (%r9,%rcx), %xmm5
    # j-1
    movq  %rax, %rdi_tmp
    subq  %r15, %rdi_tmp
    leaq  (%rsi,%rdi_tmp), %r9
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
    cmpq  $1, %rdx
    jge   .Lk_scalar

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
