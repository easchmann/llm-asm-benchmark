    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r13              # r13 = source base (A on the first pass)
    movq    %rcx, %r14              # r14 = destination base (B on the first pass)
    leaq    (%rdi,%rdi), %rbx       # rbx = 2*tsteps  (passes remaining)
    leaq    (,%r12,8), %r15         # r15 = row stride in bytes = 8*n
    leaq    -40(%r15), %r10         # vector bound: iterate while o <= 8*n - 40 (signed)
    leaq    -8(%r15), %r11          # tail bound:   iterate while o <  8*n - 8
    vbroadcastsd .LC0(%rip), %ymm15 # 0.2 broadcast to all four lanes

    testq   %rbx, %rbx
    jz      .Lepilogue              # only reachable if tsteps == 0

.Lpass_loop:                        # one pass: read r13, write r14
    leaq    -2(%r12), %rdi          # interior row count: i = 1 .. n-2
    movq    %r13, %rax              # rax = src row i-1 (row 0)
    leaq    (%r13,%r15), %rcx       # rcx = src row i   (row 1)
    leaq    (%rcx,%r15), %rdx       # rdx = src row i+1 (row 2)
    leaq    (%r14,%r15), %rsi       # rsi = dst row i   (row 1)

.Lrow_loop:
    movl    $8, %r9d                # r9 = column byte offset o = 8 (j = 1)

    cmpq    %r10, %r9               # signed: vector bound may be negative
    jg      .Ltail_check            # skip vector part if 8*n-40 < 8 (width < 4)
.Lvec_loop:                         # 4 doubles per iteration, columns j..j+3
    vmovupd (%rcx,%r9), %ymm0       # center: src[i*n + j]
    vmovupd -8(%rcx,%r9), %ymm1     # left:   src[i*n + j-1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rcx,%r9), %ymm1      # right:  src[i*n + j+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rdx,%r9), %ymm1       # down:   src[(i+1)*n + j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rax,%r9), %ymm1       # up:     src[(i-1)*n + j]
    vaddpd  %ymm1, %ymm0, %ymm0     # ((((c+l)+r)+d)+u), same order as C
    vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
    vmovupd %ymm0, (%rsi,%r9)       # dst[i*n + j]
    addq    $32, %r9
    cmpq    %r10, %r9
    jle     .Lvec_loop              # while o <= 8*n - 40 (signed)

.Ltail_check:
    cmpq    %r11, %r9
    jge     .Lrow_advance           # nothing left if o >= 8*n - 8
.Ltail_loop:                        # scalar remainder, 1..3 columns
    vmovsd  (%rcx,%r9), %xmm0       # center
    vmovsd  -8(%rcx,%r9), %xmm1     # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rcx,%r9), %xmm1      # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdx,%r9), %xmm1       # down
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%r9), %xmm1       # up
    vaddsd  %xmm1, %xmm0, %xmm0     # same evaluation order as C
    vmulsd  %xmm15, %xmm0, %xmm0    # * 0.2
    vmovsd  %xmm0, (%rsi,%r9)
    addq    $8, %r9
    cmpq    %r11, %r9
    jl      .Ltail_loop             # while o < 8*n - 8

.Lrow_advance:
    addq    %r15, %rax              # advance all four row pointers by one row
    addq    %r15, %rcx
    addq    %r15, %rdx
    addq    %r15, %rsi
    decq    %rdi
    jnz     .Lrow_loop

    xchgq   %r13, %r14              # swap source and destination for next pass
    decq    %rbx
    jnz     .Lpass_loop

.Lepilogue:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
