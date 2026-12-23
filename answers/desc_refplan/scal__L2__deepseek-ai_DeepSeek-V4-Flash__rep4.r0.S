.globl scal
scal:
    // n in %rdi, x in %rsi, a in %xmm0
    // Keep n and x in callee-saved registers? No—no need, we use volatile registers only.
    // But we do need to preserve x and n across loop counters, so copy them.
    movq %rdi, %r8          // %r8 = n (original)
    movq %rsi, %r9          // %r9 = x (original)

    // Broadcast a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0   // ymm0 = [a, a, a, a]

    // Compute vector loop bound: rax = n & -4
    movq %r8, %rax
    andq $-4, %rax          // %rax = largest multiple of 4 ≤ n

    xorl %ecx, %ecx         // i = 0

    // Check if vector part is empty
    testq %rax, %rax
    jz .scalar_loop

.vector_loop:
    cmpq %rax, %rcx
    jge .scalar_loop        // if i >= rax, done with vector part

    // Load 4 doubles: x[i..i+3]
    movq %r9, %rdx
    shlq $3, %rcx           // offset = i * 8
    addq %rcx, %rdx         // addr = x + 8*i
    vmovupd (%rdx), %ymm1   // ymm1 = x[i..i+3]

    // Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1

    // Store back
    vmovupd %ymm1, (%rdx)

    // Increment i by 4
    addq $4, %rcx
    jmp .vector_loop

.scalar_loop:
    // Now handle remaining elements: i from current rcx to n
    cmpq %r8, %rcx
    jge .done

    // Load x[i]
    movq %r9, %rdx
    movq %rcx, %r10
    shlq $3, %r10
    addq %r10, %rdx
    movsd (%rdx), %xmm1     // xmm1 = x[i]

    // Multiply by a (a is in low lane of xmm0)
    mulsd %xmm0, %xmm1

    // Store back
    movsd %xmm1, (%rdx)

    incq %rcx
    jmp .scalar_loop

.done:
    vzeroupper
    ret
