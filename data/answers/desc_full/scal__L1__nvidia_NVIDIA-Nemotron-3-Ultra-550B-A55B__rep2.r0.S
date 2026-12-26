/* scal.s - Vector scaling: x[i] = a * x[i] for i=0..n-1 */
/* System V AMD64 ABI: rdi=n, rsi=a, rdx=x */
/* Uses AVX2 (YMM registers) for 4 doubles per iteration */

.section .text
.global scal
.type scal, @function
.align 16

scal:
    /* Broadcast scalar 'a' to all lanes of ymm0 */
    vmovsd      %xmm0, %xmm0          # xmm0 = a (from rsi)
    vbroadcastsd %xmm0, %ymm0         # ymm0 = [a, a, a, a]

    movq        %rdi, %rcx            # rcx = n
    cmpq        $4, %rcx
    jl          .L_scalar             # if n < 4, go to scalar loop

    /* Vectorized loop: process 4 doubles per iteration */
    .align 16
.L_vector:
    vmulpd      (%rdx), %ymm0, %ymm1  # ymm1 = a * x[i..i+3]
    vmovupd     %ymm1, (%rdx)         # store back (unaligned)
    addq        $32, %rdx             # advance pointer by 4*8 = 32 bytes
    subq        $4, %rcx              # decrement count by 4
    jge         .L_vector             # continue while rcx >= 4

    /* Handle remainder (0..3 elements) */
    testq       %rcx, %rcx
    jz          .L_done

.L_scalar:
    /* Scalar loop using xmm0 (low 64 bits of ymm0 still hold 'a') */
    .align 4
.L_scalar_loop:
    vmovsd      (%rdx), %xmm1         # load x[i]
    vmulsd      %xmm0, %xmm1, %xmm1   # xmm1 = a * x[i]
    vmovsd      %xmm1, (%rdx)         # store back
    addq        $8, %rdx              # next element
    decq        %rcx
    jnz         .L_scalar_loop

.L_done:
    vzeroupper                        # clean up AVX state
    ret

.size scal, .-scal
