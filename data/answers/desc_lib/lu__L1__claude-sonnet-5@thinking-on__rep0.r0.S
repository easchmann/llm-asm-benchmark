.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12        # n
    movq %rsi, %r13        # A
    movq %rdx, %r14        # ipiv

    movq %r12, %rbp
    shlq $3, %rbp           # rowStride = n*8 (bytes)

    xorq %rbx, %rbx         # info = 0
    xorq %r15, %r15         # k = 0
    movq %r13, %r10         # rowK = &A[k][0]
    xorq %r11, %r11         # colOffset = k*8

.Louter:
    cmpq %r12, %r15
    jge .Ldone

    # ---- pivot search: find smallest i>=k with max |A[i][k]| ----
    leaq (%r10,%r11), %rax
    movsd (%rax), %xmm0
    movapd %xmm0, %xmm1
    andpd .Labsmask(%rip), %xmm1   # maxval
    movq %r15, %rcx                # p = k
    movq %r10, %rsi                # pivotRowPtr
    movq %rax, %rdi                # pivotAddr

    movq %r15, %rdx
    incq %rdx                      # i = k+1
    movq %r10, %r8
    addq %rbp, %r8
.Lpivot_loop:
    cmpq %r12, %rdx
    jge .Lpivot_done
    leaq (%r8,%r11), %r9
    movsd (%r9), %xmm2
    movapd %xmm2, %xmm3
    andpd .Labsmask(%rip), %xmm3
    comisd %xmm1, %xmm3
    jbe .Lpivot_next
    movapd %xmm3, %xmm1
    movq %rdx, %rcx
    movq %r8, %rsi
    movq %r9, %rdi
.Lpivot_next:
    incq %rdx
    addq %rbp, %r8
    jmp .Lpivot_loop
.Lpivot_done:

    movq %rcx, (%r14,%r11)         # ipiv[k] = p

    movsd (%rdi), %xmm4
    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm4
    jp .Lnonzero_pivot
    jne .Lnonzero_pivot
    jmp .Lzero_pivot

.Lnonzero_pivot:
    cmpq %r15, %rcx
    je .Lskip_swap

    movq %r10, %rax
    movq %rsi, %r8
    movq %r12, %r9
.Lswap_loop:
    testq %r9, %r9
    jz .Lskip_swap
    movsd (%rax), %xmm6
    movsd (%r8), %xmm7
    movsd %xmm7, (%rax)
    movsd %xmm6, (%r8)
    addq $8, %rax
    addq $8, %r8
    decq %r9
    jmp .Lswap_loop

.Lskip_swap:
    leaq (%r10,%r11), %rax
    movsd (%rax), %xmm0            # pivot value (post swap)

    movq %r15, %rdx
    incq %rdx
    movq %r10, %r8
    addq %rbp, %r8
.Ldiv_loop:
    cmpq %r12, %rdx
    jge .Ldiv_done
    leaq (%r8,%r11), %r9
    movsd (%r9), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r9)
    incq %rdx
    addq %rbp, %r8
    jmp .Ldiv_loop
.Ldiv_done:
    jmp .Lafter_pivot

.Lzero_pivot:
    testq %rbx, %rbx
    jnz .Lafter_pivot
    leaq 1(%r15), %rbx

.Lafter_pivot:
    # ---- elimination: for i=k+1..n-1, for j=k+1..n-1: A[i][j] -= A[i][k]*A[k][j]
    movq %r15, %rdx
    incq %rdx
    movq %r10, %r8
    addq %rbp, %r8
.Lelim_i_loop:
    cmpq %r12, %rdx
    jge .Lelim_i_done
    leaq (%r8,%r11), %r9
    movsd (%r9), %xmm0             # aik

    movq %r15, %rcx
    incq %rcx
    movq %r11, %rax
    addq $8, %rax
.Lelim_j_loop:
    cmpq %r12, %rcx
    jge .Lelim_j_done
    leaq (%r10,%rax), %rdi          # &A[k][j]
    leaq (%r8,%rax), %rsi           # &A[i][j]
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rsi), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rsi)
    incq %rcx
    addq $8, %rax
    jmp .Lelim_j_loop
.Lelim_j_done:
    incq %rdx
    addq %rbp, %r8
    jmp .Lelim_i_loop
.Lelim_i_done:

    incq %r15
    addq %rbp, %r10
    addq $8, %r11
    jmp .Louter

.Ldone:
    movq %rbx, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size lu, .-lu
