.section .text
.globl scal
.type scal, @function
.p2align 4
scal:
    # System V AMD64 ABI:
    # RDI = n (long)
    # XMM1 = a (double)
    # RDX = x (double *)
    #
    # All registers used (RDI, RDX, XMM0, XMM1, YMM0, YMM1) are caller-saved.
    # No stack frame required.

    # Broadcast scalar 'a' from xmm1 to all 4 lanes of ymm0
    vbroadcastsd ymm0, xmm1

    # Check if n < 4 to skip vector loop
    cmp rdi, 4
    jl .Lremainder

.Lvector_loop:
    # Process 4 doubles (32 bytes) per iteration
    # ymm1 = ymm0 * [rdx]
    vmulpd ymm1, ymm0, [rdx]
    # Store result back to memory
    vmovupd [rdx], ymm1

    # Advance pointer and decrement counter
    add rdx, 32
    sub rdi, 4

    # Loop while n >= 4
    cmp rdi, 4
    jge .Lvector_loop

.Lremainder:
    # Process remaining 0-3 elements using scalar SSE2 instructions
    test rdi, rdi
    jz .Lend

.Lscalar_loop:
    # xmm2 = xmm1 * [rdx]
    vmulsd xmm2, xmm1, [rdx]
    # Store result
    vmovsd [rdx], xmm2

    add rdx, 8
    dec rdi
    jnz .Lscalar_loop

.Lend:
    # Clear upper YMM state to avoid AVX-SSE transition penalties
    vzeroupper
    ret

.size scal, .-scal
