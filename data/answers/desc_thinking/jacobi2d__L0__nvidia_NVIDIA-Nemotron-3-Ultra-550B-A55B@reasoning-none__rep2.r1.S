.section .text
.global jacobi2d
.type jacobi2d, @function

jacobi2d:
    # tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # r8 = tsteps
    movq    %rsi, %r9          # r9 = n
    movq    %rdx, %r10         # r10 = A
    movq    %rcx, %r11         # r11 = B

    # Precompute constants
    leaq    0(,%r9,8), %r12    # r12 = n * 8 (row stride in bytes)
    movq    %r12, %r13         # r13 = row_stride
    negq    %r12               # r12 = -row_stride

    vmovsd  .LC0(%rip), %xmm0  # load 0.2
    vbroadcastsd %xmm0, %ymm0  # ymm0 = 0.2 (4 lanes)

    testq   %r8, %r8
    jle     .Lend

.Ltloop:
    # -------------------------------------------------
    # First phase: compute B from A
    # -------------------------------------------------
    movq    %r9, %rax
    subq    $2, %rax           # rax = n-2 (interior columns count)
    testq   %rax, %rax
    jle     .Lphase1_done

    movq    %r10, %r14         # r14 = A base
    movq    %r11, %r15         # r15 = B base
    addq    %r13, %r14         # A + row_stride (i=1)
    addq    %r13, %r15         # B + row_stride (i=1)

    movq    $1, %rbx           # i = 1
.Li_loop1:
    # j = 1
    movq    %r14, %rdi         # A[i][1]
    addq    $8, %rdi
    vmovupd (%rdi), %ymm1      # A[i][j]      (j=1..4)
    vmovupd -8(%rdi), %ymm2    # A[i][j-1]    (j=1..4)
    vmovupd 8(%rdi), %ymm3     # A[i][j+1]    (j=1..4)
    vmovupd (%rdi,%r13), %ymm4 # A[i+1][j]
    vmovupd (%rdi,%r12), %ymm5 # A[i-1][j]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15)      # B[i][1..4]

    # Vectorized middle columns
    leaq    1(%rax), %rcx      # rcx = n-1
    shrq    $1, %rcx           # rcx = (n-1)/2  (vector iterations)
    subq    $1, %rcx           # first iteration done
    jle     .Lscalar_tail1

    leaq    32(%r14), %rsi     # A[i] + 5*8
    leaq    32(%r15), %rdi     # B[i] + 5*8

.Lvec_loop1:
    vmovupd (%rsi), %ymm1      # A[i][j]
    vmovupd -8(%rsi), %ymm2    # A[i][j-1]
    vmovupd 8(%rsi), %ymm3     # A[i][j+1]
    vmovupd (%rsi,%r13), %ymm4 # A[i+1][j]
    vmovupd (%rsi,%r12), %ymm5 # A[i-1][j]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Lvec_loop1

.Lscalar_tail1:
    # Scalar tail for remaining columns
    movq    %r14, %rsi
    movq    %r15, %rdi
    addq    $8, %rsi           # j=1
    addq    $8, %rdi
    movq    %rax, %rcx         # n-2 columns
    subq    $4, %rcx           # 4 done by first vector
    jle     .Lnext_row1

    # Check how many vectors we did
    movq    %rax, %rdx
    subq    $1, %rdx
    shrq    $1, %rdx           # (n-1)/2 vectors total
    subq    $1, %rdx           # minus first
    imulq   $4, %rdx           # columns covered by vectors
    addq    $4, %rdx           # + first 4
    cmpq    %rax, %rdx
    jge     .Lnext_row1

    subq    %rdx, %rcx         # remaining columns
    leaq    (%rsi,%rdx,8), %rsi
    leaq    (%rdi,%rdx,8), %rdi

.Lscalar_loop1:
    vmovsd  (%rsi), %xmm1
    vaddsd  -8(%rsi), %xmm1, %xmm1
    vaddsd  8(%rsi), %xmm1, %xmm1
    vaddsd  (%rsi,%r13), %xmm1, %xmm1
    vaddsd  (%rsi,%r12), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jne     .Lscalar_loop1

.Lnext_row1:
    addq    %r13, %r14         # next row A
    addq    %r13, %r15         # next row B
    incq    %rbx
    cmpq    %r9, %rbx
    jne     .Li_loop1

.Lphase1_done:
    # -------------------------------------------------
    # Second phase: compute A from B
    # -------------------------------------------------
    movq    %r9, %rax
    subq    $2, %rax           # rax = n-2
    testq    %rax, %rax
    jle     .Lphase2_done

    movq    %r11, %r14         # r14 = B base
    movq    %r10, %r15         # r15 = A base
    addq    %r13, %r14         # B + row_stride (i=1)
    addq    %r13, %r15         # A + row_stride (i=1)

    movq    $1, %rbx           # i = 1
.Li_loop2:
    # j = 1
    movq    %r14, %rdi
    addq    $8, %rdi
    vmovupd (%rdi), %ymm1      # B[i][j]
    vmovupd -8(%rdi), %ymm2    # B[i][j-1]
    vmovupd 8(%rdi), %ymm3     # B[i][j+1]
    vmovupd (%rdi,%r13), %ymm4 # B[i+1][j]
    vmovupd (%rdi,%r12), %ymm5 # B[i-1][j]

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r15)

    leaq    1(%rax), %rcx
    shrq    $1, %rcx
    subq    $1, %rcx
    jle     .Lscalar_tail2

    leaq    32(%r14), %rsi
    leaq    32(%r15), %rdi

.Lvec_loop2:
    vmovupd (%rsi), %ymm1
    vmovupd -8(%rsi), %ymm2
    vmovupd 8(%rsi), %ymm3
    vmovupd (%rsi,%r13), %ymm4
    vmovupd (%rsi,%r12), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .Lvec_loop2

.Lscalar_tail2:
    movq    %r14, %rsi
    movq    %r15, %rdi
    addq    $8, %rsi
    addq    $8, %rdi
    movq    %rax, %rcx
    subq    $4, %rcx
    jle     .Lnext_row2

    movq    %rax, %rdx
    subq    $1, %rdx
    shrq    $1, %rdx
    subq    $1, %rdx
    imulq   $4, %rdx
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jge     .Lnext_row2

    subq    %rdx, %rcx
    leaq    (%rsi,%rdx,8), %rsi
    leaq    (%rdi,%rdx,8), %rdi

.Lscalar_loop2:
    vmovsd  (%rsi), %xmm1
    vaddsd  -8(%rsi), %xmm1, %xmm1
    vaddsd  8(%rsi), %xmm1, %xmm1
    vaddsd  (%rsi,%r13), %xmm1, %xmm1
    vaddsd  (%rsi,%r12), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jne     .Lscalar_loop2

.Lnext_row2:
    addq    %r13, %r14
    addq    %r13, %r15
    incq    %rbx
    cmpq    %r9, %rbx
    jne     .Li_loop2

.Lphase2_done:
    decq    %r8
    jne     .Ltloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 0.2

.section .text
.size jacobi2d, .Lend - jacobi2d
