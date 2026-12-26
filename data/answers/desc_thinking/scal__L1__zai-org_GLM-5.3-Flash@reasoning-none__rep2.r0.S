# scal(long n, double a, double *x)
#   x[i] <- a * x[i]  for i = 0 .. n-1
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Main loop: 256-bit AVX, 4 doubles per iteration; 0..3 remaining
# elements handled scalar. 'a' is kept in %xmm0 and also copied to the
# stack so it can be broadcast with vbroadcastsd (the memory-source
# form is AVX; the register-source form would need AVX2).

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function

# Prototype: void scal(long n, double a, double *x)
# System V AMD64: n -> %rdi, a -> %xmm0, x -> %rsi
# Clobbers only caller-saved registers: %rax, %rcx, %rdx, %xmm2, %ymm1-2.
scal:
        subq    $8, %rsp
        vmovsd  %xmm0, (%rsp)                   # stash a on the stack
        vbroadcastsd (%rsp), %ymm1              # ymm1 = { a, a, a, a }

        movq    %rsi, %rcx                      # %rcx = x (running pointer)
        movq    %rdi, %rdx                      # %rdx = n
        shrq    $2, %rdx                        # number of full 4-element blocks
        testq   %rdx, %rdx
        je      .Ltail

.Lvec_loop:
        vmulpd  (%rcx), %ymm1, %ymm2            # ymm2 = a * x[0..3]
        vmovupd %ymm2, (%rcx)                   # store back in place
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lvec_loop

        # Tail: 0..3 remaining elements, processed one at a time.
.Ltail:
        movq    %rdi, %rax                      # n (unchanged)
        andq    $3, %rax                        # n % 4 remaining elements
        jz      .Ldone
.Ltail_loop:
        vmulsd  (%rcx), %xmm0, %xmm2            # xmm2 = a * x[p]
        vmovsd  %xmm2, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        addq    $8, %rsp
        ret

        .size   scal, .-scal

        # Mark the stack as non-executable.
        .section .note.GNU-stack,"",@progbits
