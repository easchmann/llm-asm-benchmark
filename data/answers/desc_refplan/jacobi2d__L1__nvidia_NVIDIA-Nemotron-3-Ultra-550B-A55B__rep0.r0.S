.section .rodata
.align 32
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13            # callee-saved, holds row stride (8*n)

    vbroadcastsd const_0_2(%rip), %ymm15   # ymm15 = 0.2

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shlq    $1, %rdi        # rdi = 2 * tsteps (half-step counter)

half_step_loop:
    # row stride in bytes = 8 * n
    movq    %rsi, %r13
    shlq    $3, %r13        # %r13 = 8*n

    # source = %rdx, destination = %rcx
    # set up pointers for first interior row (i = 1)
    movq    %rdx, %r10      # src row i
    addq    %r13, %r10      # r10 = src + 8*n   (row 1)
    movq    %rdx, %rbx      # rbx = src row i-1 (row 0)
    movq    %rdx, %r12
    addq    %r13, %r12      # r12 = src + 8*n   (row 1)
    addq    %r13, %r12      # r12 = src + 16*n  (row 2)
    movq    %rcx, %r11
    addq    %r13, %r11      # r11 = dst + 8*n   (row 1)

    # vector loop limit: 1 + ((n-2) & -4)
    movq    %rsi, %rax
    subq    $2, %rax        # n-2
    andq    $-4, %rax       # round down to multiple of 4
    addq    $1, %rax        # rax = 1 + ((n-2) & -4)

    # row index i in %r8, from 1 to n-2 inclusive
    movq    $1, %r8
    movq    %rsi, %r9
    decq    %r9             # %r9 = n-1 (loop bound for rows)

row_loop:
    # vectorized part: j from 1 to rax-1, step 4
    movq    $1, %r9         # j = 1
    jmp     vec_loop_check

vec_loop:
    vmovupd (%r10,%r9,8), %ymm0          # center
    vmovupd -8(%r10,%r9,8), %ymm1        # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10,%r9,8), %ymm1         # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbx,%r9,8), %ymm1          # above
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r12,%r9,8), %ymm1          # below
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0         # *0.2
    vmovupd %ymm0, (%r11,%r9,8)          # store

    addq    $4, %r9

vec_loop_check:
    cmpq    %rax, %r9
    jl      vec_loop

    # scalar part: j from current r9 to n-2 inclusive
    movq    %rsi, %rax
    decq    %rax            # rax = n-1
scalar_loop_check:
    cmpq    %rax, %r9
    jge     scalar_loop_end

    movsd   (%r10,%r9,8), %xmm0          # center
    addsd   -8(%r10,%r9,8), %xmm0        # left
    addsd   8(%r10,%r9,8), %xmm0         # right
    addsd   (%rbx,%r9,8), %xmm0          # above
    addsd   (%r12,%r9,8), %xmm0          # below
    mulsd   const_0_2(%rip), %xmm0       # *0.2
    movsd   %xmm0, (%r11,%r9,8)          # store

    incq    %r9
    jmp     scalar_loop_check

scalar_loop_end:
    # advance row pointers by 8*n
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11

    incq    %r8
    cmpq    %r9, %r8        # compare i with n-1
    jl      row_loop

    # swap source and destination for next half-step
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx

    decq    %rdi
    jnz     half_step_loop

    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size jacobi2d, .-jacobi2d
