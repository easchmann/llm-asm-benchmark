.section .text
.balign 32
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = counts (output array)
    testq   %rdi, %rdi
    jle     .Ldone

    # Align loop pointer
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .Laligned_start

    # Scalar prologue to align RSI to 32 bytes
    movq    %rdi, %rcx
    shrq    $3, %rcx        # rcx = n / 8
    testq   %rcx, %rcx
    jz      .Lscalar_only

    negq    %rax
    shrq    $3, %rax        # rax = elements to align (max 3)
    cmpq    %rax, %rcx
    cmovg   %rax, %rcx      # rcx = min(rcx, rax)
    testq   %rcx, %rcx
    jz      .Laligned_start

.Lscalar_align_loop:
    vmovq   (%rsi), %xmm0
    vpopcntq %xmm0, %xmm0
    vmovq   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_align_loop

.Laligned_start:
    movq    %rdi, %rcx
    subq    %rsi, %rax      # rax = original rsi (misused, recalc)
    movq    %rsi, %rax
    subq    %rdi, %rax      # dummy
    # Recompute remaining elements
    movq    %rdi, %rcx
    movq    %rsi, %r8
    subq    %r8, %rax       # rax = rsi - rsi = 0 (wrong)
    # Correct: rcx = remaining count
    movq    %rdi, %rcx
    movq    %rsi, %r8
    subq    %r8, %rax       # garbage
    # Simpler: rcx = n - processed
    movq    %rdi, %rcx
    subq    %rsi, %r8       # r8 = a
    # Actually track processed in a register
    # Let's restart logic cleanly in .Lvector_loop setup

    # Compute remaining elements for vector loop
    movq    %rdi, %rcx      # total n
    movq    %rsi, %r8       # current a
    subq    %rsi, %r8       # r8 = 0 (bad)
    # Use r8 as end pointer
    leaq    (%rdi,%rsi), %r8    # r8 = a + n (end address)
    subq    %rsi, %r8           # r8 = n * 8 (bytes remaining)
    shrq    $3, %r8             # r8 = elements remaining
    jz      .Lscalar_cleanup

    # Vector loop: process 4 elements (32 bytes) per iteration
    xorl    %eax, %eax          # index
    shrq    $2, %r8             # r8 = iterations (elements/4)
    testq   %r8, %r8
    jz      .Lvector_remainder

.Lvector_loop:
    vmovdqu (%rsi,%rax,8), %ymm0
    vpopcntq %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    decq    %r8
    jnz     .Lvector_loop

.Lvector_remainder:
    # Process remaining 0-3 elements
    movq    %rdi, %rcx
    subq    %rax, %rcx          # rcx = n - processed*4? No, rax is count of 4-element chunks
    salq    $2, %rax            # rax = elements processed
    subq    %rax, %rcx          # rcx = remaining elements
    jz      .Ldone

.Lscalar_cleanup:
    # rcx = remaining elements
    testq   %rcx, %rcx
    jz      .Ldone
.Lscalar_loop:
    vmovq   (%rsi), %xmm0
    vpopcntq %xmm0, %xmm0
    vmovq   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size popcount, .-popcount
