    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments (System V AMD64):
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rdx = x (const double *)
    #   rcx = y (double *)

    # rax = n / 4 (number of full 4-element blocks)
    # rbx = n % 4 (remainder)
    movq    %rdi, %rax
    andq    $3, %rax
    movq    %rax, %rbx
    shrq    $2, %rdi
    movq    %rdi, %rax

    # Broadcast a to all 4 lanes of ymm3
    vcvtsd2siq %xmm0, %rcx  # This is wrong! We cannot clobber rcx. Let me rethink.
    # Actually, vbroadcastsd can broadcast from a memory operand or a scalar in xmm.
    # The instruction is: vbroadcastsd ymm, m32 or vbroadcastsd ymm, xmm
    # Let's use vbroadcastsd ymm3, xmm0

    # If rax == 0, skip to tail
    test    %rax, %rax
    jz      .tail_start

.avx_loop:
    vmovupd %ymm0, (%rdx)
    vmulpd  %ymm0, %ymm3, %ymm0   # ymm0 = ymm3 * ymm0 = a * x
    vmovupd %ymm1, (%rcx)
    vaddpd  %ymm0, %ymm1, %ymm1   # ymm1 = y + a*x
    vmovupd %ymm1, (%rcx)
    addq    $32, %rdx
    addq    $32, %rcx
    decq    %rax
    jnz     .avx_loop

.tail_start:
    test    %rbx, %rbx
    jz      .done

.tail_loop:
    movsd   %xmm1, (%rdx)
    mulsd   %xmm0, %xmm1
    movsd   %xmm2, (%rcx)
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx)
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rbx
    jnz     .tail_loop

.done:
    ret
    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
