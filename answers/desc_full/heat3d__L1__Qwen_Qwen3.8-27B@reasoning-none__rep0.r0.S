    .section .rodata
    .align 8
.Lc0125:
    .quad   0x3F80000000000000   # 0.125

    .section .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # r12 = tsteps, rbx = n, r13 = A, r14 = B
    movq    %rdi, %r12
    movq    %rsi, %rbx
    movq    %rdx, %r13
    movq    %rcx, %r14

    # r15 = n*n
    movq    %rbx, %r15
    imulq   %rbx, %r15

    # r11 = n - 2 (max interior index)
    leaq    -2(%rbx), %r11

    # Load 0.125
    movapd  .Lc0125(%rip), %xmm0

    cmpq    $0, %r12
    jle     .Ldone

.Lstep:
    # ========== PASS 1: B[i][j][k] = 0.125*(A neighbors sum + 2*A center) ==========
    # i: 1 to n-2
    movq    $1, %rax
.Lp1_i:
    # r8 = i * n * n
    movq    %rax, %r8
    imulq   %rbx, %r8
    imulq   %rbx, %r8

    # j: 1 to n-2
    movq    $1, %rcx
.Lp1_j:
    # r9 = j * n
    movq    %rcx, %r9
    imulq   %rbx, %r9

    # k: 1 to n-2
    movq    $1, %rdx
.Lp1_k:
    # r10 = (i*n + j)*n + k = r8 + r9 + rdx
    leaq    (%r8,%r9), %r10
    addq    %rdx, %r10

    # Load A values
    # center = A[r10]
    movapd  (%r13,%r10,8), %xmm1
    # north = A[r10 + n*n]
    leaq    (%r10,%r15), %rax
    movapd  (%r13,%rax,8), %xmm2
    # south = A[r10 - n*n]
    movq    %r10, %rax
    subq    %r15, %rax
    movapd  (%r13,%rax,8), %xmm3
    # east = A[r10 + n]
    leaq    (%r10,%rbx), %rax
    movapd  (%r13,%rax,8), %xmm4
    # west = A[r10 - n]
    movq    %r10, %rax
    subq    %rbx, %rax
    movapd  (%r13,%rax,8), %xmm5
    # top = A[r10 + 1]
    leaq    1(%r10), %rax
    movapd  (%r13,%rax,8), %xmm6
    # bottom = A[r10 - 1]
    leaq    -1(%r10), %rax
    movapd  (%r13,%rax,8), %xmm7

    # sum = north + south + east + west + top + bottom
    addpd   %xmm2, %xmm3    # xmm3 = north + south
    addpd   %xmm4, %xmm5    # xmm5 = east + west
    addpd   %xmm6, %xmm7    # xmm7 = top + bottom
    addpd   %xmm3, %xmm5    # xmm5 = north+south+east+west
    addpd   %xmm7, %xmm5    # xmm5 = sum of 6 neighbors

    # total = sum + 2*center
    addpd   %xmm1, %xmm1    # xmm1 = 2*center
    addpd   %xmm1, %xmm5    # xmm5 = sum + 2*center
    mulpd   %xmm0, %xmm5    # xmm5 = 0.125 * (sum + 2*center) = result

    # Store to B[r10]
    movapd  %xmm5, (%r14,%r10,8)

    # Next k
    addq    $1, %rdx
    cmpq    %r11, %rdx
    jbe     .Lp1_k

    # Next j
    addq    $1, %rcx
    cmpq    %r11, %rcx
    jbe     .Lp1_j

    # Next i
    addq    $1, %rax
    cmpq    %r11, %rax
    jbe     .Lp1_i

    # ========== PASS 2: A[i][j][k] = 0.125*(B neighbors sum + 2*B center) ==========
    movq    $1, %rax
.Lp2_i:
    movq    %rax, %r8
    imulq   %rbx, %r8
    imulq   %rbx, %r8

    movq    $1, %rcx
.Lp2_j:
    movq    %rcx, %r9
    imulq   %rbx, %r9

    movq    $1, %rdx
.Lp2_k:
    leaq    (%r8,%r9), %r10
    addq    %rdx, %r10

    # Load B values (r14 = B)
    movapd  (%r14,%r10,8), %xmm1
    leaq    (%r10,%r15), %rax
    movapd  (%r14,%rax,8), %xmm2
    movq    %r10, %rax
    subq    %r15, %rax
    movapd  (%r14,%rax,8), %xmm3
    leaq    (%r10,%rbx), %rax
    movapd  (%r14,%rax,8), %xmm4
    movq    %r10, %rax
    subq    %rbx, %rax
    movapd  (%r14,%rax,8), %xmm5
    leaq    1(%r10), %rax
    movapd  (%r14,%rax,8), %xmm6
    leaq    -1(%r10), %rax
    movapd  (%r14,%rax,8), %xmm7

    addpd   %xmm2, %xmm3
    addpd   %xmm4, %xmm5
    addpd   %xmm6, %xmm7
    addpd   %xmm3, %xmm5
    addpd   %xmm7, %xmm5

    addpd   %xmm1, %xmm1
    addpd   %xmm1, %xmm5
    mulpd   %xmm0, %xmm5

    # Store to A[r10]
    movapd  %xmm5, (%r13,%r10,8)

    addq    $1, %rdx
    cmpq    %r11, %rdx
    jbe     .Lp2_k

    addq    $1, %rcx
    cmpq    %r11, %rcx
    jbe     .Lp2_j

    addq    $1, %rax
    cmpq    %r11, %rax
    jbe     .Lp2_i

    # Next timestep
    decq    %r12
    jne     .Lstep

.Ldone:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size heat3d, .-heat3d
