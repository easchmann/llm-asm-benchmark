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

    # constants in ymm registers
    leaq  .Lconsts(%rip), %rax
    vbroadcastsd (%rax), %ymm8
    vbroadcastsd 8(%rax), %ymm9

.Ltime_loop:
    testq %r12, %r12
    jz    .Ldone

    # ---- Phase 1: B = f(A) ----
    # src = A (r13), dst = B (r14)
    # We'll use rsi=src, rdi=dst but save them first
    movq  %r13, %rsi
    movq  %r14, %rdi
    call  .Lcompute_phase

    # ---- Phase 2: A = f(B) ----
    movq  %r14, %rsi
    movq  %r13, %rdi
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
# Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm0-ymm7
# Does NOT clobber rbx, rbp, r12, r13, r14, r15
# -------------------------------------------------------
.Lcompute_phase:
    # r10 = n-2 (interior max index)
    movq  %rbp, %r10
    subq  $2, %r10

    # r8 = i loop counter
    movq  $1, %r8

.Li_loop:
    cmpq  %r10, %r8
    jg    .Lphase_done

    # r9 = j loop counter
    movq  $1, %r9

.Lj_loop:
    cmpq  %r10, %r9
    jg    .Lnext_i

    # compute base offset for (i,j):  i*n*n*8 + j*n*8
    movq  %r8, %rax
    imulq %rbx, %rax          # i * (n*n*8)
    movq  %r9, %rcx
    imulq %r15, %rcx          # j * (n*8)
    addq  %rcx, %rax          # rax = base offset in bytes

    # --- vector part: handle k = 1..n-2 in blocks of 4 ---
    # Need to save r10 because we'll use it as temporary
    pushq %r10

    movq  $1, %rdx            # k = 1 (start)

.Lk_vec:
    # Check if we have at least 4 elements left: k+3 <= n-2
    movq  %rbp, %r10
    subq  $5, %r10            # n-5
    cmpq  %r10, %rdx
    jg    .Lk_rem_start

    # Offset for current k in bytes
    movq  %rdx, %r10
    shlq  $3, %r10            # r10 = k*8

    # Base pointer for src
    leaq  (%rsi,%rax), %rcx   # src_base + offset

    # Load A[i][j][k..k+3]
    vmovupd (%rcx,%r10), %ymm0    # current

    # Load A[i][j][k-1..k+2] (k-1 is valid since k>=1)
    vmovupd -8(%rcx,%r10), %ymm1  # k-1

    # Load A[i][j][k+1..k+4]
    vmovupd 8(%rcx,%r10), %ymm2   # k+1

    # A[i+1][j][k..k+3] - offset + n*n*8
    leaq  (%rax,%rbx), %r11
    leaq  (%rsi,%r11), %rcx
    vmovupd (%rcx,%r10), %ymm3

    # A[i-1][j][k..k+3] - offset - n*n*8
    movq  %rax, %r11
    subq  %rbx, %r11
    leaq  (%rsi,%r11), %rcx
    vmovupd (%rcx,%r10), %ymm4

    # A[i][j+1][k..k+3] - offset + n*8
    leaq  (%rax,%r15), %r11
    leaq  (%rsi,%r11), %rcx
    vmovupd (%rcx,%r10), %ymm5

    # A[i][j-1][k..k+3] - offset - n*8
    movq  %rax, %r11
    subq  %r15, %r11
    leaq  (%rsi,%r11), %rcx
    vmovupd (%rcx,%r10), %ymm6

    # Compute: 0.25*cur + 0.125*(sum of six neighbours)
    vaddpd %ymm3, %ymm4, %ymm3    # A[i+1] + A[i-1]
    vaddpd %ymm5, %ymm6, %ymm5    # A[j+1] + A[j-1]
    vaddpd %ymm3, %ymm5, %ymm3    # (i+1)+(i-1)+(j+1)+(j-1)
    vaddpd %ymm1, %ymm2, %ymm1    # (k-1)+(k+1)
    vaddpd %ymm3, %ymm1, %ymm3    # sum of all six neighbours
    vmulpd %ymm9, %ymm3, %ymm3    # * 0.125
    vmulpd %ymm8, %ymm0, %ymm0    # * 0.25
    vaddpd %ymm0, %ymm3, %ymm0    # final result

    # Store to dst
    leaq  (%rdi,%rax), %rcx
    vmovupd %ymm0, (%rcx,%r10)

    # Advance k by 4
    addq  $4, %rdx
    jmp   .Lk_vec

.Lk_rem_start:
    # Scalar remainder loop
    # rdx is current k value
    movq  %rbp, %r10
    subq  $2, %r10            # n-2

    # Check if we have any scalar left
    cmpq  %r10, %rdx
    jg    .Ldone_i_j

.Lk_scalar:
    # k = rdx, process single element
    movq  %rdx, %r11
    shlq  $3, %r11            # r11 = k*8

    leaq  (%rsi,%rax), %rcx   # src_base + offset
    movsd (%rcx,%r11), %xmm0  # current
    movsd -8(%rcx,%r11), %xmm1 # k-1 (always valid since k>=1)
    movsd 8(%rcx,%r11), %xmm2  # k+1 (always valid since k<=n-2)

    # i+1
    leaq  (%rax,%rbx), %r10
    leaq  (%rsi,%r10), %rcx
    movsd (%rcx,%r11), %xmm3

    # i-1
    movq  %rax, %r10
    subq  %rbx, %r10
    leaq  (%rsi,%r10), %rcx
    movsd (%rcx,%r11), %xmm4

    # j+1
    leaq  (%rax,%r15), %r10
    leaq  (%rsi,%r10), %rcx
    movsd (%rcx,%r11), %xmm5

    # j-1
    movq  %rax, %r10
    subq  %r15, %r10
    leaq  (%rsi,%r10), %rcx
    movsd (%rcx,%r11), %xmm6

    # Combine
    addsd %xmm3, %xmm4
    addsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    addsd %xmm1, %xmm2
    addsd %xmm6, %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm0
    addsd %xmm0, %xmm2

    leaq  (%rdi,%rax), %rcx
    movsd %xmm2, (%rcx,%r11)

    incq  %rdx
    movq  %rbp, %r10
    subq  $2, %r10            # n-2
    cmpq  %r10, %rdx
    jle   .Lk_scalar

.Ldone_i_j:
    # Restore saved r10
    popq  %r10

    # Next j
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
