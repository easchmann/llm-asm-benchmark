    .text
    .globl scal
    .type scal, @function

scal:
    # System V x86-64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (double *)

    movq    %rdi, %rax          # rax = n
    testq   %rax, %rax
    je      .Ldone              # if n == 0, return

    movq    %rdx, %rcx          # rcx = x

    # Broadcast a to ymm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a, a, a, a}

    # Main loop: process 4 doubles at a time
.Lloop4:
    cmpq    $4, %rax
    jl      .Lend4              # if rax < 4, go to remainder

    # Unaligned load, multiply, store
    vmovupd (%rcx), %ymm1       # load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1 # multiply by a
    vmovupd %ymm1, (%rcx)       # store back

    addq    $32, %rcx           # 4 * 8 = 32 bytes
    subq    $4, %rax
    jmp     .Lloop4

.Lend4:
    # Handle remaining elements (0-3)
    # We know rax < 4 here, so rax is 0, 1, 2, or 3

    # Check if rax >= 1
    cmpq    $1, %rax
    jb      .Ldone

    movsd   (%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    subq    $1, %rax

    # Check if rax >= 1
    cmpq    $1, %rax
    jb      .Ldone

    movsd   (%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    subq    $1, %rax

    # Check if rax >= 1
    cmpq    $1, %rax
    jb      .Ldone

    movsd   (%rcx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    subq    $1, %rax

.Ldone:
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
