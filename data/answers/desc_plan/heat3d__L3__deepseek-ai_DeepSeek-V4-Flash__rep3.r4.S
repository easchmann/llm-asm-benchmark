    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Check if n <= 2 (no interior points)
    cmp     $2, %rsi
    jle     .Ldone

    # rbx = n
    mov     %rsi, %rbx

    # r10 = n * 8 (row stride in bytes)
    mov     %rsi, %r10
    shl     $3, %r10

    # r11 = n*n*8 (plane stride in bytes)
    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r11

    # Load constants
    movsd   .Lconst_0125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm8

    movsd   .Lconst_6(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm9

    # r12 = A base, r13 = B base
    mov     %rdx, %r12
    mov     %rcx, %r13

    # r14 = tsteps counter
    mov     %rdi, %r14

.Ltstep_loop:
    # Phase 1: A -> B
    mov     %r12, %r15
    mov     %r13, %rbp
    call    .Lheat_kernel

    # Phase 2: B -> A
    mov     %r13, %r15
    mov     %r12, %rbp
    call    .Lheat_kernel

    dec     %r14
    jnz     .Ltstep_loop

    jmp     .Ldone

# Internal kernel: performs one full pass from source (r15) to dest (rbp)
.Lheat_kernel:
    # i loop: from 1 to n-2
    mov     $1, %rax
.Li_loop:
    # if i >= n-1, done
    mov     %rbx, %r13
    sub     $1, %r13
    cmp     %r13, %rax
    jge     .Lkernel_done

    # compute src_plane = r15 + i*r11
    mov     %rax, %rcx
    imul    %r11, %rcx
    add     %r15, %rcx

    # compute dst_plane = rbp + i*r11
    mov     %rax, %rdx
    imul    %r11, %rdx
    add     %rbp, %rdx

    # j loop: from 1 to n-2
    mov     $1, %rsi
.Lj_loop:
    mov     %rbx, %r13
    sub     $1, %r13
    cmp     %r13, %rsi
    jge     .Lnext_i

    # src_row = src_plane + j*r10
    mov     %rsi, %r8
    imul    %r10, %r8
    add     %rcx, %r8

    # dst_row = dst_plane + j*r10
    mov     %rsi, %r9
    imul    %r10, %r9
    add     %rdx, %r9

    # k = 1
    mov     $1, %rdi

    # vectorized part: process 4 doubles at a time
    mov     %rbx, %rax
    sub     $2, %rax
    shr     $2, %rax
    test    %rax, %rax
    jz      .Lscalar_start

    # save vector count in r13
    mov     %rax, %r13

.Lvec_loop:
    # load center: src_row + k*8
    lea     (%r8,%rdi,8), %r14
    vmovupd (%r14), %ymm0

    # left neighbor
    vmovupd -8(%r14), %ymm1
    # right neighbor
    vmovupd 8(%r14), %ymm2

    # previous j
    mov     %r14, %rax
    sub     %r10, %rax
    vmovupd (%rax), %ymm3

    # next j
    mov     %r14, %rax
    add     %r10, %rax
    vmovupd (%rax), %ymm4

    # previous i
    mov     %r14, %rax
    sub     %r11, %rax
    vmovupd (%rax), %ymm5

    # next i
    mov     %r14, %rax
    add     %r11, %rax
    vmovupd (%rax), %ymm6

    # sum = all neighbors
    vaddpd  %ymm1, %ymm0, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7

    # subtract 6*center
    vmulpd  %ymm9, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm7, %ymm7

    # multiply by 0.125
    vmulpd  %ymm8, %ymm7, %ymm7

    # store to dst
    lea     (%r9,%rdi,8), %r14
    vmovupd %ymm7, (%r14)

    add     $4, %rdi
    dec     %r13
    jnz     .Lvec_loop

.Lscalar_start:
    # handle remaining k
    mov     %rbx, %rax
    sub     $2, %rax
    cmp     %rdi, %rax
    jl      .Lj_done

.Lscalar_loop:
    lea     (%r8,%rdi,8), %r14
    movsd   (%r14), %xmm0
    movsd   -8(%r14), %xmm1
    addsd   8(%r14), %xmm1

    mov     %r14, %rax
    sub     %r10, %rax
    addsd   (%rax), %xmm1

    mov     %r14, %rax
    add     %r10, %rax
    addsd   (%rax), %xmm1

    mov     %r14, %rax
    sub     %r11, %rax
    addsd   (%rax), %xmm1

    mov     %r14, %rax
    add     %r11, %rax
    addsd   (%rax), %xmm1

    mulsd   .Lconst_6(%rip), %xmm0
    subsd   %xmm0, %xmm1
    mulsd   .Lconst_0125(%rip), %xmm1

    lea     (%r9,%rdi,8), %r14
    movsd   %xmm1, (%r14)

    inc     %rdi
    mov     %rbx, %rax
    sub     $2, %rax
    cmp     %rdi, %rax
    jge     .Lscalar_loop

.Lj_done:
    inc     %rsi
    jmp     .Lj_loop

.Lnext_i:
    inc     %rax
    jmp     .Li_loop

.Lkernel_done:
    ret

    .section .rodata
    .align 8
.Lconst_6:
    .double 6.0
    .align 8
.Lconst_0125:
    .double 0.125

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d
