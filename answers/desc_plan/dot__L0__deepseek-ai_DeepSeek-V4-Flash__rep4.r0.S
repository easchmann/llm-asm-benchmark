.globl dot
.type dot, @function

dot:
    # Save callee-saved registers
    push %rbx

    # rax = n (original)
    mov %rdi, %rax

    # r8 = n / 4 * 4 (number of elements covered by vector loop)
    mov %rdi, %r8
    shr $2, %r8
    shl $2, %r8

    # Preserve y pointer in rbx (y is callee-saved safe)
    mov %rdx, %rbx

    # Initialize accumulator to 0.0
    xor %xmm0, %xmm0

    # Check if there are at least 4 elements for vector loop
    test %r8, %r8
    jz .tail_entry

    # Vector loop: process 4 doubles at a time using AVX2
    xor %r9, %r9            # index = 0
.Lloop_vec:
    vmovupd (%rsi, %r9, 8), %ymm1   # load 4 doubles from x[i..i+3]
    vmovupd (%rbx, %r9, 8), %ymm2   # load 4 doubles from y[i..i+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0 # ymm0 += ymm1 * ymm2
    add $4, %r9
    cmp %r8, %r9
    jl .Lloop_vec

    # Reduce ymm0 to xmm0: sum all 4 lanes
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits → xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = low + high

.tail_entry:
    # rax = remaining elements after vector loop
    mov %rdi, %rax
    sub %r8, %rax
    jle .done

    # Pointers to start of tail
    lea (%rsi, %r8, 8), %rcx        # rcx = &x[r8]
    lea (%rbx, %r8, 8), %rdx        # rdx = &y[r8]
    xor %r9d, %r9d                  # tail index = 0

.Ltail_loop:
    movsd (%rcx, %r9, 8), %xmm1     # load x element
    movsd (%rdx, %r9, 8), %xmm2     # load y element
    mulsd %xmm2, %xmm1              # xmm1 = x[i] * y[i]
    addsd %xmm1, %xmm0              # accumulator += product
    inc %r9
    cmp %rax, %r9
    jl .Ltail_loop

.done:
    # Restore callee-saved registers
    pop %rbx
    ret
