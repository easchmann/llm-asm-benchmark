    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = 2*tsteps (half-steps)
    addq    %rdi, %rdi

    # r15 = 8*n*n  (bytes per i-plane)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    # load 0.125 into ymm15
    vbroadcastsd .Lconst_125(%rip), %ymm15

    # r11 = 1 + ((n-2) & ~3)  -> end of vector range
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    %rax, %r11

half_step_loop:
    # r8 = i = 1
    movq    $1, %r8

i_loop:
    cmpq    %rsi, %r8
    jge     i_done
    # r8 = i-1 temporarily for indexing; we'll restore at bottom
    subq    $1, %r8
    # r9 = j = 1
    movq    $1, %r9

j_loop:
    # Check j < n-1
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     j_done

    # compute offset: (i*n + j)*n  in elements
    # first, r9 is j, r8 is i-1, so actual i = r8+1
    # compute ( (r8+1)*n + j ) * n * 8
    movq    %r8, %rax
    incq    %rax                # i
    imulq   %rsi, %rax          # i*n
    addq    %r9, %rax           # i*n + j
    imulq   %rsi, %rax          # (i*n+j)*n   in elements
    shlq    $3, %rax            # bytes

    leaq    (%rdx,%rax), %r14   # r14 = source line pointer (i,j,0)
    # destination line = rcx + offset
    leaq    (%rcx,%rax), %r13   # r13 = dst line pointer

    # rbx = src - r15  (i-1 line)
    movq    %r14, %rbx
    subq    %r15, %rbx

    # rbp = src + r15  (i+1 line)
    movq    %r14, %rbp
    addq    %r15, %rbp

    # r12 = src - 8*n  (j-1 line)
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %r14, %r12
    subq    %rax, %r12

    # rdi_tmp = r14 + 8*n
    movq    %r14, %r11_tmp
    addq    %rax, %r11_tmp

    # restore i
    addq    $1, %r8

    # k = 1
    movq    $1, %r10

    # vector loop
k_vector_loop:
    cmpq    %r11, %r10
    jge     k_scalar_loop

    # c = r14 + 8*k
    leaq    (%r14,%r10,8), %rax

    # d_i = up - 2*c + down  (up=rbp, down=rbx)
    vmovupd (%rbp,%r10,8), %ymm0
    vmovupd (%rbx,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax), %ymm2
    vaddpd  %ymm2, %ymm2, %ymm3
    vsubpd  %ymm3, %ymm0, %ymm0

    # d_j = right - 2*c + left  (right=r11_tmp, left=r12)
    vmovupd (%r11_tmp,%r10,8), %ymm4
    vmovupd (%r12,%r10,8), %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vsubpd  %ymm3, %ymm4, %ymm4

    # d_k = c_next - 2*c + c_prev
    vmovupd 8(%rax), %ymm1
    vmovupd -8(%rax), %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vsubpd  %ymm3, %ymm1, %ymm1

    # result = c + 0.125*(d_i + d_j + d_k)
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    # store to destination
    vmovupd %ymm0, (%r13,%r10,8)

    addq    $4, %r10
    jmp     k_vector_loop

k_scalar_loop:
    cmpq    %rsi, %r10
    jge     k_done

    # c = r14 + 8*k
    leaq    (%r14,%r10,8), %rax

    # d_i
    movsd   (%rbp,%r10,8), %xmm0
    addsd   (%rbx,%r10,8), %xmm0
    movsd   (%rax), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0

    # d_j
    movsd   (%r11_tmp,%r10,8), %xmm2
    addsd   (%r12,%r10,8), %xmm2
    subsd   %xmm1, %xmm2

    # d_k
    movsd   8(%rax), %xmm3
    addsd   -8(%rax), %xmm3
    subsd   %xmm1, %xmm3

    # result
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    mulsd   .Lconst_125(%rip), %xmm0
    addsd   %xmm1, %xmm0

    movsd   %xmm0, (%r13,%r10,8)

    incq    %r10
    jmp     k_scalar_loop

k_done:
    incq    %r9
    jmp     j_loop

j_done:
    incq    %r8
    jmp     i_loop

i_done:
    # swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     half_step_loop

    # epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.Lconst_125:
    .double 0.125

    .size heat3d, .-heat3d
