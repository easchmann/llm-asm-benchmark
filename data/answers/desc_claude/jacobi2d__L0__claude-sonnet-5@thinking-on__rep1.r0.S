    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # r12 = tsteps (outer loop counter)
    mov  %rsi, %r13        # r13 = n
    mov  %rdx, %r14        # r14 = A
    mov  %rcx, %r15        # r15 = B

    lea  -1(%r13), %rbx    # rbx = n - 1  (exclusive upper bound for i,j)

    movsd const_02(%rip), %xmm1   # xmm1 = 0.2, kept constant throughout

.outer_loop:
    cmp  $0, %r12
    jle  .done

    # ---------------- compute B from A ----------------
    mov  $1, %rdi          # i = 1
.i_loop_AtoB:
    cmp  %rbx, %rdi
    jge  .i_loop_AtoB_end

    mov  %rdi, %rax
    imul %r13, %rax        # rax = i*n
    lea  (%r14,%rax,8), %r10   # rowA  = A + i*n
    lea  (%r15,%rax,8), %r11   # rowB  = B + i*n

    mov  %rax, %rcx
    sub  %r13, %rcx
    lea  (%r14,%rcx,8), %r8    # rowA_prev = A + (i-1)*n

    mov  %rax, %rcx
    add  %r13, %rcx
    lea  (%r14,%rcx,8), %r9    # rowA_next = A + (i+1)*n

    mov  $1, %rsi          # j = 1
.j_loop_AtoB:
    cmp  %rbx, %rsi
    jge  .j_loop_AtoB_end

    movsd (%r10,%rsi,8), %xmm0        # A[i][j]
    movsd -8(%r10,%rsi,8), %xmm2      # A[i][j-1]
    addsd %xmm2, %xmm0
    movsd 8(%r10,%rsi,8), %xmm2       # A[i][j+1]
    addsd %xmm2, %xmm0
    movsd (%r9,%rsi,8), %xmm2         # A[i+1][j]
    addsd %xmm2, %xmm0
    movsd (%r8,%rsi,8), %xmm2         # A[i-1][j]
    addsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rsi,8)        # B[i][j]

    inc  %rsi
    jmp  .j_loop_AtoB
.j_loop_AtoB_end:

    inc  %rdi
    jmp  .i_loop_AtoB
.i_loop_AtoB_end:

    # ---------------- compute A from B ----------------
    mov  $1, %rdi          # i = 1
.i_loop_BtoA:
    cmp  %rbx, %rdi
    jge  .i_loop_BtoA_end

    mov  %rdi, %rax
    imul %r13, %rax        # rax = i*n
    lea  (%r15,%rax,8), %r10   # rowB  = B + i*n
    lea  (%r14,%rax,8), %r11   # rowA  = A + i*n

    mov  %rax, %rcx
    sub  %r13, %rcx
    lea  (%r15,%rcx,8), %r8    # rowB_prev = B + (i-1)*n

    mov  %rax, %rcx
    add  %r13, %rcx
    lea  (%r15,%rcx,8), %r9    # rowB_next = B + (i+1)*n

    mov  $1, %rsi          # j = 1
.j_loop_BtoA:
    cmp  %rbx, %rsi
    jge  .j_loop_BtoA_end

    movsd (%r10,%rsi,8), %xmm0        # B[i][j]
    movsd -8(%r10,%rsi,8), %xmm2      # B[i][j-1]
    addsd %xmm2, %xmm0
    movsd 8(%r10,%rsi,8), %xmm2       # B[i][j+1]
    addsd %xmm2, %xmm0
    movsd (%r9,%rsi,8), %xmm2         # B[i+1][j]
    addsd %xmm2, %xmm0
    movsd (%r8,%rsi,8), %xmm2         # B[i-1][j]
    addsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rsi,8)        # A[i][j]

    inc  %rsi
    jmp  .j_loop_BtoA
.j_loop_BtoA_end:

    inc  %rdi
    jmp  .i_loop_BtoA
.i_loop_BtoA_end:

    dec  %r12
    jmp  .outer_loop

.done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
const_02:
    .double 0.2
