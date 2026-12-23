.text
.globl atax
.type atax, @function

atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %rbx          # x
    movq %r8,  %r15          # y
    movq %r9,  %r11          # tmp

    # Zero y[]
    xorq %rcx, %rcx
.Lzero_y:
    cmpq %r13, %rcx
    jge .Lzero_y_done
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    jmp .Lzero_y
.Lzero_y_done:

    # Outer loop over rows of A
.Lrow_loop:
    testq %r12, %r12
    jz .Ldone

    # tmp[i] = sum_j A[i][j] * x[j]
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx

.Ldot_loop:
    cmpq %r13, %rcx
    jge .Ldot_done
    movsd (%r14,%rcx,8), %xmm1
    movsd (%rbx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .Ldot_loop
.Ldot_done:

    movsd %xmm0, (%r11)      # store tmp[i]
    movsd %xmm0, (%rsp)      # keep tmp[i] for y update loop
    addq $8, %r11

    # y[j] += A[i][j] * tmp[i]
    xorq %rcx, %rcx

.Lupd_loop:
    cmpq %r13, %rcx
    jge .Lupd_done
    movsd (%r15,%rcx,8), %xmm1   # y[j]
    movsd (%r14,%rcx,8), %xmm2   # A[i][j]
    movsd (%rsp), %xmm0          # tmp[i]
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r15,%rcx,8)
    incq %rcx
    jmp .Lupd_loop
.Lupd_done:

    # Advance A to next row
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r14

    decq %r12
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size atax, .-atax
