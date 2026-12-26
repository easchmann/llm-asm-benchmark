    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r8  = n
    # r9  = n*n
    # r12 = tsteps counter
    movq %rsi, %r8
    movq %r8, %r9
    imulq %r8, %r9          # r9 = n*n

    movq %rdi, %r12

tstep_loop:
    # ============================================
    # Phase 1: A -> B
    # ============================================
    movq $1, %rbp           # i = 1
i_loop1:
    cmpq %r8, %rbp
    jge i_done1

    # plane offset = i * n^2
    movq %rbp, %rax
    imulq %r9, %rax
    leaq (%rdx,%rax,8), %r13   # r13 = &A[i*n^2]
    leaq (%rcx,%rax,8), %r14   # r14 = &B[i*n^2]

    movq $1, %rbx           # j = 1
j_loop1:
    cmpq %r8, %rbx
    jge j_done1

    # row offset = j * n
    movq %rbx, %rax
    imulq %r8, %rax
    leaq (%r13,%rax,8), %r15   # r15 = &A[i*n^2 + j*n]
    leaq (%r14,%rax,8), %r10   # r10 = &B[i*n^2 + j*n]

    # k loop, vectorized by 4
    movq $1, %r11           # k = 1
    movq %r8, %rax
    subq $2, %rax           # rax = n-2 (last valid k)
k_loop1:
    cmpq %rax, %r11
    jg k_done1

    # Load center (4 doubles)
    movq %r11, %rsi
    vmovupd (%r15,%rsi,8), %ymm0

    # x-neighbors: A[i-1,j,k] + A[i+1,j,k]
    movq %r9, %rax
    negq %rax
    movq %r11, %rsi
    vmovupd (%r15,%rax,8), %ymm1
    addq %r9, %rsi
    vaddpd (%r15,%rsi,8), %ymm1, %ymm1

    # y-neighbors: A[i,j-1,k] + A[i,j+1,k]
    movq %r8, %rax
    negq %rax
    movq %r11, %rsi
    vmovupd (%r15,%rax,8), %ymm2
    addq %r8, %rsi
    vaddpd (%r15,%rsi,8), %ymm2, %ymm2

    # z-neighbors: A[i,j,k-1] + A[i,j,k+1]
    movq %r11, %rsi
    leaq -8(%r15,%rsi,8), %rax
    vmovupd (%rax), %ymm3
    leaq 8(%r15,%rsi,8), %rax
    vaddpd (%rax), %ymm3, %ymm3

    # sum = x+y+z
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    # result = 0.125*sum + 0.25*center
    vmovapd %ymm1, %ymm2
    vmulpd const_0125(%rip), %ymm2, %ymm2
    vmovapd %ymm0, %ymm3
    vmulpd const_025(%rip), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    # store to B
    movq %r11, %rsi
    vmovupd %ymm2, (%r10,%rsi,8)

    addq $4, %r11
    jmp k_loop1
k_done1:
    incq %rbx
    jmp j_loop1
j_done1:
    incq %rbp
    jmp i_loop1
i_done1:

    # ============================================
    # Phase 2: B -> A
    # ============================================
    movq $1, %rbp
i_loop2:
    cmpq %r8, %rbp
    jge i_done2

    movq %rbp, %rax
    imulq %r9, %rax
    leaq (%rcx,%rax,8), %r13   # &B[i*n^2]
    leaq (%rdx,%rax,8), %r14   # &A[i*n^2]

    movq $1, %rbx
j_loop2:
    cmpq %r8, %rbx
    jge j_done2

    movq %rbx, %rax
    imulq %r8, %rax
    leaq (%r13,%rax,8), %r15   # &B[i*n^2 + j*n]
    leaq (%r14,%rax,8), %r10   # &A[i*n^2 + j*n]

    movq $1, %r11
    movq %r8, %rax
    subq $2, %rax
k_loop2:
    cmpq %rax, %r11
    jg k_done2

    # Load center (4 doubles)
    movq %r11, %rsi
    vmovupd (%r15,%rsi,8), %ymm0

    # x-neighbors
    movq %r9, %rax
    negq %rax
    vmovupd (%r15,%rax,8), %ymm1
    movq %r11, %rsi
    addq %r9, %rsi
    vaddpd (%r15,%rsi,8), %ymm1, %ymm1

    # y-neighbors
    movq %r8, %rax
    negq %rax
    vmovupd (%r15,%rax,8), %ymm2
    movq %r11, %rsi
    addq %r8, %rsi
    vaddpd (%r15,%rsi,8), %ymm2, %ymm2

    # z-neighbors
    movq %r11, %rsi
    leaq -8(%r15,%rsi,8), %rax
    vmovupd (%rax), %ymm3
    leaq 8(%r15,%rsi,8), %rax
    vaddpd (%rax), %ymm3, %ymm3

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    vmovapd %ymm1, %ymm2
    vmulpd const_0125(%rip), %ymm2, %ymm2
    vmovapd %ymm0, %ymm3
    vmulpd const_025(%rip), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    movq %r11, %rsi
    vmovupd %ymm2, (%r10,%rsi,8)

    addq $4, %r11
    jmp k_loop2
k_done2:
    incq %rbx
    jmp j_loop2
j_done2:
    incq %rbp
    jmp i_loop2
i_done2:

    decq %r12
    jnz tstep_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 32
const_0125:
    .double 0.125, 0.125, 0.125, 0.125
const_025:
    .double 0.25, 0.25, 0.25, 0.25
