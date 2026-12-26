    .text
    .globl gemm
    .type gemm,@function
gemm:
    # Arguments (SysV AMD64):
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm8        # ymm8 = alpha broadcast (xmm8 low = alpha)
    vbroadcastsd %xmm1, %ymm9        # ymm9 = beta  broadcast (xmm9 low = beta)

    leaq    (,%rsi,8), %rbx          # rbx = nj*8  (C/B row stride in bytes)
    leaq    (,%rdx,8), %r12          # r12 = nk*8  (A row stride in bytes)

    movq    %rsi, %rax
    andq    $-4, %rax
    movq    %rax, %r11               # r11 = nj rounded down to multiple of 4

    movq    %rcx, %r13               # r13 = row_C = C
    movq    %r8,  %r14               # r14 = row_A = A

    xorq    %r10, %r10               # i = 0

.Li_loop:
    cmpq    %rdi, %r10
    jge     .Li_done

    # ---- C[i][*] = beta * C[i][*] ----
    xorq    %rax, %rax
.Lscale_vec:
    cmpq    %r11, %rax
    jge     .Lscale_rem
    vmovupd (%r13,%rax,8), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
.Lscale_rem:
    cmpq    %rsi, %rax
    jge     .Lscale_done
    vmovsd  (%r13,%rax,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lscale_rem
.Lscale_done:

    # ---- accumulate over k ----
    movq    %r9, %r15                # row_B = B (k = 0)
    xorq    %r8, %r8                 # k = 0
.Lk_loop:
    cmpq    %rdx, %r8
    jge     .Lk_done

    vmovsd  (%r14,%r8,8), %xmm2      # a = A[i][k]
    vmulsd  %xmm8, %xmm2, %xmm2      # xmm2 = alpha * a
    vbroadcastsd %xmm2, %ymm2        # ymm2 = (alpha*a) broadcast

    xorq    %rax, %rax               # j = 0
.Lj_vec:
    cmpq    %r11, %rax
    jge     .Lj_rem
    vmovupd (%r15,%rax,8), %ymm0     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0      # alpha*a*B
    vmovupd (%r13,%rax,8), %ymm1     # C[i][j..j+3]
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lj_vec
.Lj_rem:
    cmpq    %rsi, %rax
    jge     .Lj_done
    vmovsd  (%r15,%rax,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r13,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lj_rem
.Lj_done:

    addq    %rbx, %r15               # row_B += nj*8
    incq    %r8
    jmp     .Lk_loop
.Lk_done:

    addq    %rbx, %r13               # row_C += nj*8
    addq    %r12, %r14               # row_A += nk*8
    incq    %r10
    jmp     .Li_loop

.Li_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
