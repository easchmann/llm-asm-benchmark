.globl scal
.type scal, @function

scal:
    # Prologue: save callee-saved registers we use
    pushq %rbx
    pushq %r12

    # Load a into xmm1 (low 64 bits) and broadcast to ymm1
    vmovapd %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Compute vector_count = n / 4
    movq %rdi, %rax
    movq %rax, %rbx
    shrq $2, %rbx            # rbx = floor(n/4)

    # If vector_count == 0, skip vector loop
    testq %rbx, %rbx
    jz .L_tail

    # r12 = byte offset for vector loop (start at 0)
    xorl %r12d, %r12d

.L_vector_loop:
    # Load 4 doubles from x + r12
    vmovupd (%rdx, %r12), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx, %r12)

    # Advance offset and decrement counter
    addq $32, %r12
    decq %rbx
    jnz .L_vector_loop

.L_tail:
    # remainder = n % 4
    movq %rdi, %rcx
    andq $3, %rcx
    jz .L_done

    # pointer = x + (vector_count * 4) * 8 = x + vector_count * 32
    # already have r12 = vector_count * 32 if vector loop ran,
    # but if vector_count == 0, r12 = 0.
    # Use r12 as byte offset for tail start.
    leaq (%rdx, %r12), %r8

.L_tail_loop:
    vmovsd (%r8), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r8)
    addq $8, %r8
    decq %rcx
    jnz .L_tail_loop

.L_done:
    # Restore callee-saved registers and return
    popq %r12
    popq %rbx
    ret

.size scal, .-scal
