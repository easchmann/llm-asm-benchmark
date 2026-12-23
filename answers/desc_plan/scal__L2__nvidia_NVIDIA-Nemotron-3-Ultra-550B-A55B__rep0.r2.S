.section .text
.balign 16
.globl scal
.type scal, @function
scal:
    /* 
     * System V AMD64 ABI calling convention:
     *   RDI = n (long)
     *   XMM0 = a (double)
     *   RSI = x (double *)
     * Returns: void
     *
     * Caller-saved registers we use: RAX, RCX, RDX, RSI, RDI, XMM0, XMM1, YMM0, YMM1
     * No callee-saved registers touched, no stack frame needed.
     */

    /* Broadcast scalar 'a' to all four lanes of YMM0 */
    vbroadcastsd    %xmm0, %ymm0

    /* Compute vector loop count (n / 4) and remainder (n % 4) */
    movq    %rdi, %rcx            # RCX = n
    shrq    $2, %rcx              # RCX = n / 4  (number of 256-bit chunks)
    andq    $3, %rdi              # RDI = n % 4  (remainder elements)
    movq    %rdi, %rdx            # RDX = remainder count (0-3)

    /* Vector loop: process 4 doubles per iteration */
    xorq    %rax, %rax            # RAX = byte offset, starts at 0
    testq   %rcx, %rcx
    jz      remainder_loop        # Skip vector loop if n < 4

vec_loop:
    vmovupd (%rsi,%rax), %ymm1    # Load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # Multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi,%rax)    # Store back 4 doubles
    addq    $32, %rax             # Advance by 32 bytes (4 * 8)
    decq    %rcx
    jnz     vec_loop

remainder_loop:
    testq   %rdx, %rdx
    jz      done                  # No remainder elements

    /* RAX already holds the correct byte offset (n_vec * 32) after the vector loop,
     * or 0 if the vector loop was skipped. Do NOT reset it here. */

rem_loop:
    vmovsd  (%rsi,%rax), %xmm1    # Load one double
    vmulsd  %xmm0, %xmm1, %xmm1   # Multiply by scalar 'a' (low 64 bits of XMM0)
    vmovsd  %xmm1, (%rsi,%rax)    # Store back one double
    addq    $8, %rax              # Advance by 8 bytes
    decq    %rdx
    jnz     rem_loop

done:
    ret

.size scal, .-scal
