    .text
    .globl heat3d
heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # r12 = tsteps
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = B

    # Compute n*n into rbp
    movq %r13, %rbp
    imulq %rbp, %rbp         # rbp = n*n

    # Compute m = n - 2 (interior count)
    movq %r13, %r11
    subq $2, %r11            # r11 = m

    # Constants for the stencil
    .section .rodata
    .align 8
.LC0:
    .double 0.25
.LC1:
    .double 0.125
    .text

    # Load constants into xmm3 and xmm4
    movsd .LC0(%rip), %xmm3  # xmm3 = 0.25
    movsd .LC1(%rip), %xmm4  # xmm4 = 0.125

    # Outer loop over tsteps
    xorl %eax, %eax          # step counter = 0
.Lstep_loop:
    cmpq %r12, %rax
    jge .Ldone

    # ========================
    # Pass 1: B = A + 0.125*(sum of 6 neighbours)
    # ========================
    movq $1, %rax            # i = 1
.Li1:
    cmpq %r11, %rax
    jg .Li1_done
    movq $1, %rbx            # j = 1
.Lj1:
    cmpq %r11, %rbx
    jg .Lj1_done
    movq $1, %rcx            # k = 1
.Lk1:
    cmpq %r11, %rcx
    jg .Lk1_done

    # compute idx = (i*n + j)*n + k
    movq %rax, %rdx
    imulq %r13, %rdx          # i*n
    addq %rbx, %rdx           # i*n + j
    imulq %r13, %rdx          # (i*n + j)*n
    addq %rcx, %rdx           # idx

    # load A[idx] -> xmm0
    movsd (%r14,%rdx,8), %xmm0

    # sum of six neighbours -> xmm1
    pxor %xmm1, %xmm1

    # A[idx+1]
    movq %rdx, %rsi
    incq %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # A[idx-1]
    movq %rdx, %rsi
    decq %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # A[idx+n]
    movq %rdx, %rsi
    addq %r13, %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # A[idx-n]
    movq %rdx, %rsi
    subq %r13, %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # A[idx+n*n]
    movq %rdx, %rsi
    addq %rbp, %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # A[idx-n*n]
    movq %rdx, %rsi
    subq %rbp, %rsi
    movsd (%r14,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # result = 0.25*A[idx] + 0.125*sum
    mulsd %xmm3, %xmm0       # 0.25 * A
    mulsd %xmm4, %xmm1       # 0.125 * sum
    addsd %xmm0, %xmm1       # result in xmm1

    # store to B[idx]
    movsd %xmm1, (%r15,%rdx,8)

    incq %rcx                # k++
    jmp .Lk1
.Lk1_done:
    incq %rbx                # j++
    jmp .Lj1
.Lj1_done:
    incq %rax                # i++
    jmp .Li1
.Li1_done:

    # ========================
    # Pass 2: A = B + 0.125*(sum of 6 neighbours)
    # ========================
    movq $1, %rax            # i = 1
.Li2:
    cmpq %r11, %rax
    jg .Li2_done
    movq $1, %rbx            # j = 1
.Lj2:
    cmpq %r11, %rbx
    jg .Lj2_done
    movq $1, %rcx            # k = 1
.Lk2:
    cmpq %r11, %rcx
    jg .Lk2_done

    # compute idx
    movq %rax, %rdx
    imulq %r13, %rdx         # i*n
    addq %rbx, %rdx          # i*n + j
    imulq %r13, %rdx         # (i*n + j)*n
    addq %rcx, %rdx          # idx

    # load B[idx] -> xmm0
    movsd (%r15,%rdx,8), %xmm0

    # sum of six neighbours -> xmm1
    pxor %xmm1, %xmm1

    # B[idx+1]
    movq %rdx, %rsi
    incq %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # B[idx-1]
    movq %rdx, %rsi
    decq %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # B[idx+n]
    movq %rdx, %rsi
    addq %r13, %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # B[idx-n]
    movq %rdx, %rsi
    subq %r13, %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # B[idx+n*n]
    movq %rdx, %rsi
    addq %rbp, %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # B[idx-n*n]
    movq %rdx, %rsi
    subq %rbp, %rsi
    movsd (%r15,%rsi,8), %xmm2
    addsd %xmm2, %xmm1

    # result = 0.25*B[idx] + 0.125*sum
    mulsd %xmm3, %xmm0       # 0.25 * B
    mulsd %xmm4, %xmm1       # 0.125 * sum
    addsd %xmm0, %xmm1       # result in xmm1

    # store to A[idx]
    movsd %xmm1, (%r14,%rdx,8)

    incq %rcx                # k++
    jmp .Lk2
.Lk2_done:
    incq %rbx                # j++
    jmp .Lj2
.Lj2_done:
    incq %rax                # i++
    jmp .Li2
.Li2_done:

    incq %rax                # step counter++
    jmp .Lstep_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
