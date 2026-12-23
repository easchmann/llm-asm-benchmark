.text
.globl dot
.type dot, @function
dot:
    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double *)
    #   rdx = y (const double *)

    xorpd   %xmm0, %xmm0          # sum0 = 0
    xorpd   %xmm1, %xmm1          # sum1 = 0
    testq   %rdi, %rdi
    jle     .L_return

    # Align x to 32-byte boundary for AVX aligned loads
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .L_aligned_loop_start
    shrq    $3, %rax              # misaligned bytes / 8 = misaligned elements
    cmpq    %rdi, %rax
    cmova   %rdi, %rax            # cnt = min(misaligned_elements, n)
    testq   %rax, %rax
    jz      .L_aligned_loop_start

.L_scalar_align:
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .L_scalar_align
    subq    %rax, %rdi            # rdi -= original cnt (but rax is 0 now, need original)
    # Actually, better to save cnt in rcx
    # Let's redo alignment loop with counter in rcx

    # Rewriting alignment part for correctness:
    # We jumped here from start, rdi=n, rsi=x, rdx=y
    # Let's restart logic mentally:
    # test n, jle return
    # mov rsi, rax; and $31, rax; jz aligned
    # shr $3, rax -> rax = misaligned_elements
    # mov rax, rcx
    # cmp rdi, rcx; cmova rdi, rcx -> rcx = cnt
    # test rcx, jz aligned
    # scalar loop using rcx
    # sub rcx, rdi
    # jmp aligned

    # Since I'm writing linear code, I will write the correct version directly below.
    # The above commented block was a draft. The actual code follows.

    # ... (Actual code starts at _start label or just continues) ...
    # Let's write the complete function cleanly.

    # I will output the final cleaned code in the final block.
    # This scratchpad is for reasoning.

    # Correct structure:
    # dot:
    #   xorpd xmm0, xmm0
    #   test rdi, rdi; jle ret
    #   mov rsi, rax; and $31, rax; jz vec_loop
    #   shr $3, rax
    #   mov rax, rcx
    #   cmp rdi, rcx; cmova rdi, rcx
    #   test rcx, rcx; jz vec_loop
    # align_loop:
    #   movsd (rsi), xmm2; mulsd (rdx), xmm2; addsd xmm2, xmm0
    #   add $8, rsi; add $8, rdx; dec rcx; jnz align_loop
    #   sub rcx, rdi
    # vec_loop:
    #   cmp $4, rdi; jl scalar_tail
    #   vmovapd (rsi), ymm0; vmovapd (rdx), ymm1
    #   vmulpd ymm1, ymm0, ymm0
    #   vaddpd ymm0, ymm2, ymm2  (accumulator)
    #   add $32, rsi; add $32, rdx; sub $4, rdi; jmp vec_loop
    # scalar_tail:
    #   test rdi, rdi; jz reduce
    # tail_loop:
    #   movsd (rsi), xmm3; mulsd (rdx), xmm3; addsd xmm3, xmm0
    #   add $8, rsi; add $8, rdx; dec rdi; jnz tail_loop
    # reduce:
    #   vextractf128 $1, ymm2, xmm3
    #   vaddpd xmm3, xmm2, xmm2
    #   vhaddpd xmm2, xmm2, xmm2
    #   vaddsd xmm2, xmm0, xmm0
    # ret

    # Wait, I used xmm0 for scalar sum. ymm2 for vector sum.
    # At reduce, xmm2 holds low 128 of ymm2 (sum0, sum1). xmm3 holds high 128 (sum2, sum3).
    # vaddpd xmm3, xmm2 -> xmm2 = [sum0+sum2, sum1+sum3]
    # vhaddpd xmm2, xmm2 -> xmm2 = [sum0+sum2+sum1+sum3, ...]
    # vaddsd xmm2, xmm0 -> xmm0 = total.

    # This looks correct.
