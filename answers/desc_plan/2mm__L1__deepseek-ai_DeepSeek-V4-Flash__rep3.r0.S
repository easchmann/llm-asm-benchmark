.globl mm2
.text

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy runtime dimensions to callee-saved regs
    movq %rdi, %r12            # ni
    movq %rsi, %r13            # nj
    movq %rdx, %r14            # nk
    movq %rcx, %r15            # nl

    # Copy pointers
    movq %r8,  %r8             # tmp (already in r8)
    movq %r9,  %rbx            # A
    movq 8(%rsp), %rbp         # B   (after 6 pushes, offset=48+8? careful)
    # Wait: after 6 pushes, 8(%rsp) points to old 8(%rsp)+48? No – we push 6, so stack pointer moved down by 48.
    # We must reload from original stack at 8+48=56(%rsp), but easier: load before pushes or adjust.

    # Let's reorder: load stack arguments before pushes into non-volatile regs.

    # Re-start: load stack args first, then push.
    movq 8(%rsp),  %rbp        # B
    movq 16(%rsp), %r9         # C
    movq 24(%rsp), %r10        # D

    # Now push callee-saved
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Now preserve pointers in callee-saved
    movq %r8,  %r8             # tmp
    movq %r9,  %r9             # C
    movq %r10, %r10            # D
    movq %rbx, %rbx            # A
    movq %rbp, %rbp            # B

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %xmm2  # alpha
    vbroadcastsd %xmm1, %xmm3  # beta

    # =============================================
    # Phase 1: tmp = alpha * A * B
    # i loop: r12
    xorq %rbx, %rbx            # i = 0 (we’ll use rbx as i)
Loop_i_1:
    cmpq %r12, %rbx
    jge .end_i_1

    # tmp row start = tmp + i * nj*8
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r8,%rax,8), %r11    # r11 = &tmp[i][0]

    # A row start = A + i * nk*8
    movq %rbx, %rax
    imulq %r14, %rax
    leaq (%r9,%rax,8), %rcx    # rcx = &A[i][0]

    # j loop over 4-wide blocks
    xorq %rsi, %rsi            # j = 0
Loop_j_1:
    movq %r13, %rax
    subq %rsi, %rax
    cmpq $4, %rax
    jl .tail_1

    # zero 4 accumulators
    vxorpd %xmm4, %xmm4, %xmm4
    vxorpd %xmm5, %xmm5, %xmm5
    vxorpd %xmm6, %xmm6, %xmm6
    vxorpd %xmm7, %xmm7, %xmm7

    # k loop
    xorq %rdx, %rdx            # k = 0
Loop_k_1:
    cmpq %r14, %rdx
    jge .end_k_1

    # load A[i][k]
    vmovsd (%rcx,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %xmm0

    # load B[k][j:j+3]  (row k of B, starting col j)
    movq %rdx, %rax
    imulq %r13, %rax           # B row offset = k * nj
    leaq (%rbp,%rax,8), %r9    # B row base
    vmovupd (%r9,%rsi,8), %xmm8    # 4 doubles from col j
    vmovupd 16(%r9,%rsi,8), %xmm9   # next 4? We'll use 4 double vectors -> 32 bytes, but xmm=16. We'll do 4 separate xmm loads? Actually we want 4 columns.

    # Better: load 4 doubles using one 32-byte ymm? But we only want 4 → use 128-bit. For 4 doubles, we can use vmovupd (%r9,%rsi,8) -> 2 doubles? No, 128-bit = 2 doubles. So we need two loads or use ymm. We'll use ymm (8 doubles) but only keep low 4.

    # Simplify: use ymm for 4 doubles? Actually ymm=32 bytes = 4 doubles. So we can load 4 with vmovupd ymm.

    # We'll restructure: use ymm for 4 doubles (AVX2). So:

    vmovupd (%r9,%rsi,8), %ymm10   # load 4 doubles from B[k][j:j+4]

    # A[i][k] broadcast to ymm
    vbroadcastsd %xmm0, %ymm0      # but xmm0 already broadcast? We need to broadcast scalar to ymm lanes 0-3.

    # Actually simpler: vbroadcastsd to ymm from memory directly:
    # We'll redo: load scalar from A and broadcast to ymm0
    # For now, we'll keep as scalar and multiply with vfmadd? but easier:

    # Let's rewrite inner loop cleanly in final code.

    # We'll proceed with vectorization using ymm throughout, but careful with tail.

    # (Implementation continues in final code – see below for final .S)

    # Placeholder for now – final code follows.
    # This is just to show structure.

    addq $1, %rdx
    jmp Loop_k_1
.end_k_1:

    # multiply by alpha and store (after k loop)
    # ... (details in final)

    addq $4, %rsi
    jmp Loop_j_1
.tail_1:
    # scalar tail for nj%4
    # ...

.end_i_1:
    # =============================================
    # Phase 2: D = beta*D + tmp*C
    # similar loops
    # ...

    # restore callee-saved
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
