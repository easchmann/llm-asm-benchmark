    .text
    .globl jacobi2d
    .type jacobi2d, @function

    # Macro for one Jacobi pass:
    #   dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1] + src[i+1][j] + src[i-1][j])
    # Arguments: \src = base register for source matrix
    #            \dst = base register for destination matrix
    .macro JACOBI_PASS src, dst
        # r12 = n, rbp = row_stride (n*8)
        # rbx holds current row index i
        # compute offset = i * n (in doubles) and addresses of row i
        movq %rbx, %rcx
        imulq %r12, %rcx            # i * n
        leaq (%\src,%rcx,8), %r8    # src_row = src_base + i*n*8
        leaq (%\dst,%rcx,8), %r9    # dst_row = dst_base + i*n*8

        # prepare vector and scalar loop
        movq $1, %r10               # j = 1 (interior column index)
        movq %r12, %r11
        subq $2, %r11               # M = n-2
        movq %r11, %rax
        shrq $2, %rax               # vector count (M/4)
        movq %rax, %rcx             # loop counter for vectors
        testq %rcx, %rcx
        jz .Lscalar_\@              # if no full vectors, go to scalar

    .Lvector_\@:
        # load five vectors: left, center, right, up, down
        leaq -8(%r8,%r10,8), %rax
        vmovupd (%rax), %ymm0       # left
        leaq (%r8,%r10,8), %rax
        vmovupd (%rax), %ymm1       # center
        leaq 8(%r8,%r10,8), %rax
        vmovupd (%rax), %ymm2       # right
        leaq (%r8,%r10,8), %rax
        subq %rbp, %rax
        vmovupd (%rax), %ymm3       # up
        leaq (%r8,%r10,8), %rax
        addq %rbp, %rax
        vmovupd (%rax), %ymm4       # down

        # sum = left + center + right + up + down
        vaddpd %ymm1, %ymm0, %ymm0
        vaddpd %ymm2, %ymm0, %ymm0
        vaddpd %ymm3, %ymm0, %ymm0
        vaddpd %ymm4, %ymm0, %ymm0

        # result = sum * 0.2
        vmulpd %ymm15, %ymm0, %ymm0

        # store result
        leaq (%r9,%r10,8), %rax
        vmovupd %ymm0, (%rax)

        addq $4, %r10               # j += 4
        decq %rcx
        jnz .Lvector_\@

    .Lscalar_\@:
        # process remaining elements (j = current r10 .. M)
        cmpq %r11, %r10
        jg .Lrow_done_\@
        # load five scalar values
        leaq (%r8,%r10,8), %rax
        vmovsd (%rax), %xmm0        # center
        leaq -8(%r8,%r10,8), %rax
        vmovsd (%rax), %xmm1        # left
        leaq 8(%r8,%r10,8), %rax
        vmovsd (%rax), %xmm2        # right
        leaq (%r8,%r10,8), %rax
        subq %rbp, %rax
        vmovsd (%rax), %xmm3        # up
        leaq (%r8,%r10,8), %rax
        addq %rbp, %rax
        vmovsd (%rax), %xmm4        # down

        vaddsd %xmm1, %xmm0, %xmm0
        vaddsd %xmm2, %xmm0, %xmm0
        vaddsd %xmm3, %xmm0, %xmm0
        vaddsd %xmm4, %xmm0, %xmm0
        mulsd %xmm15, %xmm0         # * 0.2

        leaq (%r9,%r10,8), %rax
        vmovsd %xmm0, (%rax)

        incq %r10
        jmp .Lscalar_\@
    .Lrow_done_\@:
    .endm

jacobi2d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set up constant 0.2 in xmm15 (scalar) and ymm15 (broadcast)
    leaq .Lc05(%rip), %rax
    vmovsd (%rax), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Move arguments to callee-saved registers
    movq %rdi, %r15      # tsteps
    movq %rsi, %r12      # n
    movq %rdx, %r13      # A
    movq %rcx, %r14      # B

    # row_stride = n * 8
    movq %r12, %rbp
    shlq $3, %rbp

    # precompute n-1 for row loop bound
    leaq -1(%r12), %rdx

.Ltsteps_loop:
    # Pass 1: B = 0.2 * (A stencil)
    movq $1, %rbx          # i = 1
.Lpass1_row:
    cmpq %rdx, %rbx
    jge .Lpass1_done
    JACOBI_PASS r13, r14   # src=A, dst=B
    incq %rbx
    jmp .Lpass1_row
.Lpass1_done:

    # Pass 2: A = 0.2 * (B stencil)
    movq $1, %rbx          # i = 1
.Lpass2_row:
    cmpq %rdx, %rbx
    jge .Lpass2_done
    JACOBI_PASS r14, r13   # src=B, dst=A
    incq %rbx
    jmp .Lpass2_row
.Lpass2_done:

    decq %r15
    jnz .Ltsteps_loop

    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc05:
    .double 0.2
    .size jacobi2d, .-jacobi2d
