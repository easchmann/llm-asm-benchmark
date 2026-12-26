# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# Computes y = A^T (A x). tmp holds the intermediate vector A x (length m).
#
# Register use (System V AMD64):
#   rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp on entry.
#   Saved in callee-saved registers:
#     r12 = m, r13 = n, r14 = A, r15 = x, rbp = y, rbx = tmp
#   r10 = loop index i, r11 = row pointer, rax = column index j,
#   rdx = even loop bound (n & ~1), xmm0..xmm3 = scratch.

    .text
    .globl atax
    .type atax, @function

atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # m
    mov %rsi, %r13          # n
    mov %rdx, %r14          # A
    mov %rcx, %r15          # x
    mov %r8,  %rbp          # y
    mov %r9,  %rbx          # tmp

    # ---- Step 1: tmp[i] = dot(A[i,:], x) ----
    xor %r10, %r10          # i = 0
    mov %r14, %r11          # row pointer = A
.L1row:
    cmp %r12, %r10
    jge .L1done

    xorpd %xmm0, %xmm0      # packed accumulator
    xor %rax, %rax          # j = 0
    mov %r13, %rdx
    and $-2, %rdx           # even bound
.L1col:
    cmp %rdx, %rax
    jge .L1tail
    movupd (%r11,%rax,8), %xmm1
    movupd (%r15,%rax,8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    add $2, %rax
    jmp .L1col
.L1tail:
    cmp %r13, %rax
    jge .L1red
    movsd (%r11,%rax,8), %xmm1
    mulsd (%r15,%rax,8), %xmm1
    addsd %xmm1, %xmm0
.L1red:
    movapd %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd %xmm1, %xmm0      # low lane = dot product
    movsd %xmm0, (%rbx,%r10,8)

    lea (%r11,%r13,8), %r11 # next row
    inc %r10
    jmp .L1row
.L1done:

    # ---- Step 2: y[j] = 0 for all j ----
    xor %rax, %rax
    xorpd %xmm0, %xmm0
.L2z:
    cmp %r13, %rax
    jge .L2done
    movsd %xmm0, (%rbp,%rax,8)
    inc %rax
    jmp .L2z
.L2done:

    # ---- Step 3: y += tmp[i] * A[i,:] for each row i ----
    xor %r10, %r10          # i = 0
    mov %r14, %r11          # row pointer = A
.L3row:
    cmp %r12, %r10
    jge .L3done

    movsd (%rbx,%r10,8), %xmm3
    unpcklpd %xmm3, %xmm3   # broadcast tmp[i] to both lanes

    xor %rax, %rax
    mov %r13, %rdx
    and $-2, %rdx
.L3col:
    cmp %rdx, %rax
    jge .L3tail
    movupd (%r11,%rax,8), %xmm1
    mulpd %xmm3, %xmm1
    movupd (%rbp,%rax,8), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rbp,%rax,8)
    add $2, %rax
    jmp .L3col
.L3tail:
    cmp %r13, %rax
    jge .L3next
    movsd (%r11,%rax,8), %xmm1
    mulsd %xmm3, %xmm1
    addsd (%rbp,%rax,8), %xmm1
    movsd %xmm1, (%rbp,%rax,8)
.L3next:
    lea (%r11,%r13,8), %r11
    inc %r10
    jmp .L3row
.L3done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
