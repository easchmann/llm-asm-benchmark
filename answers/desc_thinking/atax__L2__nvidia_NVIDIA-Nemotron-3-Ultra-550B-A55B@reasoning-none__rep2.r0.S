.section .text
.global atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64 calling convention:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

atax:
    # Prologue: save callee-saved registers we will clobber
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10          # r10 = m
    movq    %rsi, %r11          # r11 = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = x
    movq    %r8,  %r14          # r14 = y
    movq    %r9,  %r15          # r15 = tmp

    # ------------------------------------------------------------
    # Step 1: tmp = A * x
    # ------------------------------------------------------------
    xorq    %rax, %rax          # row index i = 0
.L_loop_row:
    cmpq    %r10, %rax
    jge     .L_done_tmp

    # pointers for this row
    movq    %r12, %rdi          # rdi = A
    imulq   %r11, %rax, %rdx    # rdx = i * n
    leaq    (%rdi,%rdx,8), %rdi # rdi = &A[i*n]
    movq    %r13, %rsi          # rsi = x
    movq    %r15, %rdx          # rdx = tmp
    leaq    (%rdx,%rax,8), %rdx # rdx = &tmp[i]

    # initialize accumulator
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    movq    %r11, %rcx          # rcx = n
    shrq    $3, %rcx            # rcx = n / 4 (each iter 4 doubles)
    testq   %rcx, %rcx
    jz      .L_row_tail

.L_row_vec:
    vmovupd (%rdi), %ymm2       # load 4 A elements
    vmovupd (%rsi), %ymm3       # load 4 x elements
    vmulpd  %ymm3, %ymm2, %ymm2 # A * x
    vaddpd  %ymm2, %ymm0, %ymm0 # accumulate
    vaddpd  %ymm2, %ymm1, %ymm1 # dummy to keep deps separate (helps OoO)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_row_vec

    # horizontal add of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)       # store tmp[i]

    jmp     .L_next_row

.L_row_tail:
    # scalar cleanup for n % 4
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_store_tmp
.L_row_scalar:
    vmovsd  (%rdi), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_row_scalar
.L_store_tmp:
    vmovsd  %xmm0, (%rdx)

.L_next_row:
    incq    %rax
    jmp     .L_loop_row

.L_done_tmp:
    # ------------------------------------------------------------
    # Step 2: y = A^T * tmp
    # ------------------------------------------------------------
    # zero-initialize y
    movq    %r11, %rcx          # n
    xorq    %rax, %rax
    testq   %rcx, %rcx
    jz      .L_init_done
.L_zero_y:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovupd %xmm0, (%r14,%rax,8)
    addq    $2, %rax
    cmpq    %r11, %rax
    jb      .L_zero_y
.L_init_done:

    xorq    %rax, %rax          # i = 0
.L_loop_row2:
    cmpq    %r10, %rax
    jge     .L_done

    # load tmp[i]
    vmovsd  (%r15,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # broadcast to ymm1

    # pointers
    movq    %r12, %rdi          # A
    imulq   %r11, %rax, %rdx    # i * n
    leaq    (%rdi,%rdx,8), %rdi # &A[i*n]
    movq    %r14, %rsi          # y

    movq    %r11, %rcx
    shrq    $3, %rcx            # n / 4
    testq   %rcx, %rcx
    jz      .L_row2_tail

.L_row2_vec:
    vmovupd (%rdi), %ymm0       # load 4 A elements
    vmulpd  %ymm1, %ymm0, %ymm0 # tmp[i] * A
    vaddpd  (%rsi), %ymm0, %ymm0# accumulate into y
    vmovupd %ymm0, (%rsi)       # store
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_row2_vec

.L_row2_tail:
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_next_row2
.L_row2_scalar:
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_row2_scalar

.L_next_row2:
    incq    %rax
    jmp     .L_loop_row2

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
