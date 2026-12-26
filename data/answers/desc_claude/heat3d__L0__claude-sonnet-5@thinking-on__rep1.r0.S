# heat3d: 3D heat equation stencil update (reference semantics as specified)
# void heat3d(long tsteps, long n, double *A, double *B)
#
# SysV AMD64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

.section .rodata
.align 8
c125:
    .double 0.125
c25:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # r8 = n*n
    mov  %rsi, %rax
    imul %rsi, %rax
    mov  %rax, %r8

    # r11 = n-1  (exclusive upper bound for i,j,k; interior is 1 .. n-2)
    lea  -1(%rsi), %r11

    # r12 = n*n*8 (byte stride for +/-1 in i dimension)
    mov  %r8, %r12
    shl  $3, %r12

    # r13 = n*8 (byte stride for +/-1 in j dimension)
    mov  %rsi, %r13
    shl  $3, %r13

    test %rdi, %rdi
    jz   .Ldone

.Lmain_loop:
    #########################################################
    # Phase 1: src = A (%rdx), dst = B (%rcx)
    #########################################################
    mov  $1, %r9
1:
    cmp  %r11, %r9
    jge  2f
    mov  %r9, %rax
    imul %r8, %rax           # rax = i*n2
    mov  %rax, %rbx          # rbx = row_base_i

    mov  $1, %r10
3:
    cmp  %r11, %r10
    jge  4f
    mov  %r10, %rax
    imul %rsi, %rax          # rax = j*n
    add  %rbx, %rax          # + i*n2
    add  $1, %rax            # + k(=1)
    lea  (%rdx,%rax,8), %r15 # p_src -> A[i,j,1]
    lea  (%rcx,%rax,8), %rbp # p_dst -> B[i,j,1]

    mov  $1, %r14
5:
    cmp  %r11, %r14
    jge  6f
    movsd (%r15), %xmm0      # center

    mov  %r15, %rax
    add  %r12, %rax
    movsd (%rax), %xmm1      # i+1
    mov  %r15, %rax
    sub  %r12, %rax
    movsd (%rax), %xmm2      # i-1
    addsd %xmm2, %xmm1

    mov  %r15, %rax
    add  %r13, %rax
    movsd (%rax), %xmm2      # j+1
    addsd %xmm2, %xmm1
    mov  %r15, %rax
    sub  %r13, %rax
    movsd (%rax), %xmm2      # j-1
    addsd %xmm2, %xmm1

    movsd 8(%r15), %xmm2     # k+1
    addsd %xmm2, %xmm1
    movsd -8(%r15), %xmm2    # k-1
    addsd %xmm2, %xmm1

    mulsd c125(%rip), %xmm1
    mulsd c25(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbp)

    add  $8, %r15
    add  $8, %rbp
    inc  %r14
    jmp  5b
6:
    inc  %r10
    jmp  3b
4:
    inc  %r9
    jmp  1b
2:

    #########################################################
    # Phase 2: src = B (%rcx), dst = A (%rdx)
    #########################################################
    mov  $1, %r9
1:
    cmp  %r11, %r9
    jge  2f
    mov  %r9, %rax
    imul %r8, %rax
    mov  %rax, %rbx

    mov  $1, %r10
3:
    cmp  %r11, %r10
    jge  4f
    mov  %r10, %rax
    imul %rsi, %rax
    add  %rbx, %rax
    add  $1, %rax
    lea  (%rcx,%rax,8), %r15 # p_src -> B[i,j,1]
    lea  (%rdx,%rax,8), %rbp # p_dst -> A[i,j,1]

    mov  $1, %r14
5:
    cmp  %r11, %r14
    jge  6f
    movsd (%r15), %xmm0

    mov  %r15, %rax
    add  %r12, %rax
    movsd (%rax), %xmm1
    mov  %r15, %rax
    sub  %r12, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1

    mov  %r15, %rax
    add  %r13, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1
    mov  %r15, %rax
    sub  %r13, %rax
    movsd (%rax), %xmm2
    addsd %xmm2, %xmm1

    movsd 8(%r15), %xmm2
    addsd %xmm2, %xmm1
    movsd -8(%r15), %xmm2
    addsd %xmm2, %xmm1

    mulsd c125(%rip), %xmm1
    mulsd c25(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbp)

    add  $8, %r15
    add  $8, %rbp
    inc  %r14
    jmp  5b
6:
    inc  %r10
    jmp  3b
4:
    inc  %r9
    jmp  1b
2:

    dec  %rdi
    jnz  .Lmain_loop

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.size heat3d, .-heat3d
