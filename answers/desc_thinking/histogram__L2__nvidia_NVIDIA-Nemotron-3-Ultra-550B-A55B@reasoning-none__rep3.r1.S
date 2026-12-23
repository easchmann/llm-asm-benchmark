#include <sys/syscall.h>

.text
.align 16
.globl histogram
.type histogram, @function

histogram:
    # System V AMD64 ABI register mapping:
    # RDI = n (long)
    # RSI = data (const long *)
    # RDX = nbins (long)
    # RCX = hist (long *)

    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r13          # r13 = n
    movq    %rsi, %r14          # r14 = data
    movq    %rdx, %r12          # r12 = nbins
    movq    %rcx, %r15          # r15 = hist

    # Zero-initialize hist array
    testq   %r12, %r12
    jz      .L_done             # nbins == 0 (should not happen per spec, but safe)
    xorl    %eax, %eax
    movq    %r15, %rdi
    movq    %r12, %rcx
    rep stosq                   # memset(hist, 0, nbins*8)

    # Test for zero length
    testq   %r13, %r13
    jz      .L_done

    # Check if nbins <= 256 for byte-index optimization
    cmpq    $256, %r12
    jbe     .L_byte_path

    # ============================================================
    # General case: nbins > 256 (full 64-bit indices)
    # Process 2 elements per iteration with AVX2 load
    # ============================================================
.L_general_path:
    movq    %r13, %rcx          # rcx = n
    movq    %r14, %rsi          # rsi = data
    movq    %r15, %rdi          # rdi = hist

    # Vectorized loop: 2 elements per iteration
    shrq    $1, %rcx            # rcx = n/2
    jz      .L_general_tail     # n == 1

.L_general_vec_loop:
    vmovdqu (%rsi), %ymm0       # Load 2 indices (16 bytes)
    addq    $16, %rsi

    vmovq   %xmm0, %rax         # Index 0
    vpextrq $1, %xmm0, %rdx     # Index 1

    incq    (%rdi,%rax,8)
    incq    (%rdi,%rdx,8)

    decq    %rcx
    jnz     .L_general_vec_loop

    # Handle odd element (n was odd)
    testb   $1, %r13b
    jz      .L_done
    movq    (%rsi), %rax
    incq    (%rdi,%rax,8)
    jmp     .L_done

.L_general_tail:
    # n == 1
    movq    (%rsi), %rax
    incq    (%rdi,%rax,8)
    jmp     .L_done

    # ============================================================
    # Byte-index path: nbins <= 256, indices fit in uint8_t
    # Process 32 elements per iteration (AVX2 256-bit load)
    # ============================================================
.L_byte_path:
    movq    %r13, %rcx          # rcx = n
    movq    %r14, %rsi          # rsi = data
    movq    %r15, %rdi          # rdi = hist

    # Vectorized loop: 32 elements per iteration
    shrq    $5, %rcx            # rcx = n/32
    jz      .L_byte_tail

.L_byte_vec_loop:
    vmovdqu (%rsi), %ymm0       # Load 32 bytes (indices 0-31)
    addq    $32, %rsi

    # Unpack 32x u8 -> 16x u16 (zero-extend)
    vpxor   %ymm1, %ymm1, %ymm1
    vpunpcklbw %ymm1, %ymm0, %ymm2   # Bytes 0-15 -> words 0-15
    vpunpckhbw %ymm1, %ymm0, %ymm3   # Bytes 16-31 -> words 0-15

    # Unpack 16x u16 -> 8x u32
    vpunpcklwd %ymm1, %ymm2, %ymm4
    vpunpckhwd %ymm1, %ymm2, %ymm5
    vpunpcklwd %ymm1, %ymm3, %ymm6
    vpunpckhwd %ymm1, %ymm3, %ymm7

    # Unpack 8x u32 -> 4x u64 (4 registers, each 4 indices)
    vpunpckldq %ymm1, %ymm4, %ymm8
    vpunpckhdq %ymm1, %ymm4, %ymm9
    vpunpckldq %ymm1, %ymm5, %ymm10
    vpunpckhdq %ymm1, %ymm5, %ymm11
    vpunpckldq %ymm1, %ymm6, %ymm12
    vpunpckhdq %ymm1, %ymm6, %ymm13
    vpunpckldq %ymm1, %ymm7, %ymm14
    vpunpckhdq %ymm1, %ymm7, %ymm15

    # Now ymm8-ymm15 each contain 4x 64-bit indices
    # Extract and increment using macro
    .macro do_inc ymm
        vmovq   \ymm, %rax
        incq    (%rdi,%rax,8)
        vpextrq $1, \ymm, %rax
        incq    (%rdi,%rax,8)
        vpextrq $2, \ymm, %rax
        incq    (%rdi,%rax,8)
        vpextrq $3, \ymm, %rax
        incq    (%rdi,%rax,8)
    .endm

    do_inc %ymm8
    do_inc %ymm9
    do_inc %ymm10
    do_inc %ymm11
    do_inc %ymm12
    do_inc %ymm13
    do_inc %ymm14
    do_inc %ymm15

    decq    %rcx
    jnz     .L_byte_vec_loop

    # Tail: process remaining 0-31 elements
.L_byte_tail:
    # Remaining count = n & 31
    movq    %r13, %rcx
    andq    $31, %rcx
    jz      .L_done

.L_byte_scalar_loop:
    movzbl  (%rsi), %eax        # Load byte index (zero-extend to 64-bit)
    incq    (%rdi,%rax,8)
    incq    %rsi
    decq    %rcx
    jnz     .L_byte_scalar_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
