/* heat3d: void heat3d(long tsteps, long n, double *A, double *B) */

    .text
    .globl heat3d
    .type heat3d, @function

    /* Constants */
    .section .rodata
.Lc_quarter:
    .double 0.25
.Lc_eighth:
    .double 0.125

    .text

.macro STENCIL src, dst
    movq \src, %r8
    movq \dst, %r9

    # i loop
    movq $1, %rcx
    movq %r13, %r10
    decq %r10                # r10 = n-1
i_loop_\@:
    cmpq %r10, %rcx
    jge i_loop_end_\@
    movq %rcx, %rax
    imulq %rbx, %rax         # rax = i * n2_bytes

    # j loop
    movq $1, %rdx
j_loop_\@:
    cmpq %r10, %rdx
    jge j_loop_end_\@
    movq %rdx, %r11
    imulq %rbp, %r11         # r11 = j * n_bytes
    addq %r11, %rax          # total byte offset for (i,j,0)

    leaq (%r8,%rax), %rsi    # src pointer to (i,j,0)
    leaq (%r9,%rax), %rdi    # dst pointer to (i,j,0)

    # move to (i,j,1)
    addq $8, %rsi
    addq $8, %rdi

    # save i and j for this k-loop
    pushq %rcx
    pushq %rdx

    # k loop
    movq $1, %rcx            # k = 1
    movq %r13, %r11
    subq $5, %r11            # vector_limit = n-5

vector_loop_\@:
    cmpq %r11, %rcx
    jg scalar_loop_\@

    # compute neighbor pointers for this group of 4
    leaq (%rsi,%rbx), %rdx   # i+1
    movq %rsi, %r11
    subq %rbx, %r11          # i-1
    leaq (%rsi,%rbp), %rax   # j+1
    movq %rsi, %r8
    subq %rbp, %r8           # j-1

    # load 4 doubles from each neighbour
    vmovupd (%rsi), %ymm0           # center k..k+3
    vmovupd -8(%rsi), %ymm1         # k-1
    vmovupd 8(%rsi), %ymm2          # k+1
    vmovupd (%rdx), %ymm3           # i+1
    vmovupd (%r11), %ymm4           # i-1
    vmovupd (%rax), %ymm5           # j+1
    vmovupd (%r8), %ymm6            # j-1

    # sum neighbours
    vaddpd %ymm1, %ymm2, %ymm7
    vaddpd %ymm3, %ymm4, %ymm8
    vaddpd %ymm5, %ymm6, %ymm8
    vaddpd %ymm7, %ymm8, %ymm7

    # apply coefficients
    vmulpd %ymm13, %ymm7, %ymm7    # *0.125
    vmulpd %ymm12, %ymm0, %ymm0    # *0.25
    vaddpd %ymm7, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi)

    # advance all pointers by 32 bytes (4 doubles)
    addq $32, %rsi
    addq $32, %rdi
    addq $32, %rdx
    addq $32, %r11
    addq $32, %rax
    addq $32, %r8

    addq $4, %rcx           # k += 4
    jmp vector_loop_\@

scalar_loop_\@:
    movq %r13, %r9
    decq %r9                # scalar_limit = n-1
scalar_inner_\@:
    cmpq %r9, %rcx
    jge scalar_done_\@

    # compute neighbour addresses again
    leaq (%rsi,%rbx), %rdx
    movq %rsi, %r11
    subq %rbx, %r11
    leaq (%rsi,%rbp), %rax
    movq %rsi, %r8
    subq %rbp, %r8

    # scalar loads and accumulation
    movsd (%rsi), %xmm0
    movsd -8(%rsi), %xmm1
    addsd 8(%rsi), %xmm1
    addsd (%rdx), %xmm1
    addsd (%r11), %xmm1
    addsd (%rax), %xmm1
    addsd (%r8), %xmm1

    mulsd .Lc_quarter(%rip), %xmm0
    mulsd .Lc_eighth(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)

    # advance pointers by 8 bytes
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    addq $8, %r11
    addq $8, %rax
    addq $8, %r8

    incq %rcx               # k++
    jmp scalar_inner_\@

scalar_done_\@:
    # restore i and j
    popq %rdx
    popq %rcx

    # next j
    incq %rdx
    jmp j_loop_\@

j_loop_end_\@:
    # next i
    incq %rcx
    jmp i_loop_\@

i_loop_end_\@:
.endm

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # Compute n2_bytes = n*n*8, n_bytes = n*8
    movq %r13, %rax
    imulq %r13, %rax         # n^2
    shlq $3, %rax            # *8
    movq %rax, %rbx          # n2_bytes

    movq %r13, %rax
    shlq $3, %rax            # n*8
    movq %rax, %rbp          # n_bytes

    # Load coefficients into ymm12 (0.25) and ymm13 (0.125)
    vbroadcastsd .Lc_quarter(%rip), %ymm12
    vbroadcastsd .Lc_eighth(%rip), %ymm13

    # tsteps loop
step_loop:
    STENCIL r14, r15         # B = f(A)
    STENCIL r15, r14         # A = f(B)

    decq %r12
    jnz step_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size heat3d, .-heat3d
