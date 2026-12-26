    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp

    movq    %rdi, %rax          # tsteps
    movq    %rsi, %r8           # n
    movq    %rdx, %r9           # A
    movq    %rcx, %r10          # B

    cmpq    $3, %r8
    jl      .Lexit
    testq   %rax, %rax
    jle     .Lexit

    # strides in bytes
    leaq    (,%r8,8), %r11      # s1 = 8*n
    imulq   %r8, %r8            # r8 = n*n
    leaq    (,%r8,8), %r8       # s2 = 8*n*n

.Lts_loop:
    # pass 1: A -> B
    movq    %r9,  %rdi
    movq    %r10, %rsi
    movq    %r11, %rdx
    movq    %r8,  %rcx
    movq    %rax, %r11          # keep tsteps in r11? no, call doesn't clobber rax..r11 (caller-saved)
    call    stencil_pass

    # pass 2: B -> A
    movq    %r10, %rdi
    movq    %r9,  %rsi
    movq    %r11, %rdx          # ??? fix below
    subq    $1, %rax
    jnz     .Lts_loop

.Lexit:
    movq    %rbp, %rsp
    popq    %rbp
    ret
