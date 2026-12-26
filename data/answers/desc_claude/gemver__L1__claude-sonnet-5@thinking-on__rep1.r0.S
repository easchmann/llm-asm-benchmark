.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Integer args: n=rdi, A=rsi, u1=rdx, v1=rcx, u2=r8, v2=r9
# Float args:   alpha=xmm0, beta=xmm1
# Stack args:   w=[rsp+8], x=[rsp+16], y=[rsp+24], z=[rsp+32] (at entry)

gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # After 6 pushes (48 bytes), stack args are at rsp+56..rsp+80
    mov  %rdi, %r12        # n
    mov  %rsi, %r13        # A
    mov  %rdx, %r14        # u1
    mov  %rcx, %r15        # v1
    mov  %r8,  %rbx        # u2
    mov  %r9,  %rbp        # v2
    mov  56(%rsp), %r8     # w
    mov  64(%rsp), %r9     # x
    mov  72(%rsp), %r10    # y
    mov  80(%rsp), %r11    # z

    movsd %xmm0, %xmm14    # alpha (persistent)
    movsd %xmm1, %xmm15    # beta  (persistent)

    mov  %r12, %rdi
    shl  $3, %rdi          # rdi = rowbytes = n*8 (persistent)

    #############################################################
    # Part 1: for i,j: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    #############################################################
    xor  %eax, %eax        # i = 0
    mov  %r13, %rsi        # rowptr = A
part1_outer:
    cmp  %r12, %rax
    jge  part1_outer_end

    movsd (%r14,%rax,8), %xmm2   # u1[i]
    movsd (%rbx,%rax,8), %xmm3   # u2[i]

    xor  %ecx, %ecx              # j = 0
part1_inner:
    cmp  %r12, %rcx
    jge  part1_inner_end

    movsd (%r15,%rcx,8), %xmm4   # v1[j]
    mulsd %xmm2, %xmm4           # u1[i]*v1[j]
    movsd (%rbp,%rcx,8), %xmm5   # v2[j]
    mulsd %xmm3, %xmm5           # u2[i]*v2[j]
    addsd %xmm5, %xmm4           # sum

    movsd (%rsi,%rcx,8), %xmm6   # A[i][j]
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rsi,%rcx,8)

    inc  %rcx
    jmp  part1_inner
part1_inner_end:
    add  %rdi, %rsi              # next row
    inc  %rax
    jmp  part1_outer
part1_outer_end:

    #############################################################
    # Part 2: for i: x[i] += beta * sum_j A[j][i]*y[j]
    #############################################################
    xor  %eax, %eax        # i = 0
part2_outer:
    cmp  %r12, %rax
    jge  part2_outer_end

    lea  (%r13,%rax,8), %rdx     # colptr = &A[0][i]
    pxor %xmm2, %xmm2             # accumulator = 0

    xor  %ecx, %ecx              # j = 0
part2_inner:
    cmp  %r12, %rcx
    jge  part2_inner_end

    movsd (%rdx), %xmm3          # A[j][i]
    movsd (%r10,%rcx,8), %xmm4   # y[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    add  %rdi, %rdx              # move to next row, same column
    inc  %rcx
    jmp  part2_inner
part2_inner_end:
    mulsd %xmm15, %xmm2          # beta * sum
    movsd (%r9,%rax,8), %xmm3    # x[i]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9,%rax,8)

    inc  %rax
    jmp  part2_outer
part2_outer_end:

    #############################################################
    # Part 3: for i: x[i] += z[i]
    #############################################################
    xor  %eax, %eax
part3_loop:
    cmp  %r12, %rax
    jge  part3_end

    movsd (%r9,%rax,8), %xmm2
    movsd (%r11,%rax,8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%rax,8)

    inc  %rax
    jmp  part3_loop
part3_end:

    #############################################################
    # Part 4: for i: w[i] += alpha * sum_j A[i][j]*x[j]
    #############################################################
    xor  %eax, %eax
    mov  %r13, %rsi        # rowptr = A
part4_outer:
    cmp  %r12, %rax
    jge  part4_outer_end

    pxor %xmm2, %xmm2             # accumulator = 0
    xor  %ecx, %ecx               # j = 0
part4_inner:
    cmp  %r12, %rcx
    jge  part4_inner_end

    movsd (%rsi,%rcx,8), %xmm3    # A[i][j]
    movsd (%r9,%rcx,8), %xmm4     # x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc  %rcx
    jmp  part4_inner
part4_inner_end:
    mulsd %xmm14, %xmm2           # alpha * sum
    movsd (%r8,%rax,8), %xmm3     # w[i]
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8,%rax,8)

    add  %rdi, %rsi               # next row
    inc  %rax
    jmp  part4_outer
part4_outer_end:

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

.size gemver, .-gemver
