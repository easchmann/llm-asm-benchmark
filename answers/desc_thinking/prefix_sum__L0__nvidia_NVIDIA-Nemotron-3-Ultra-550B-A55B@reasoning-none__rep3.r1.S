.text
.globl prefix_sum
.type prefix_sum, @function
.align 32

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    testq   %rdi, %rdi
    jle     .Lreturn

    # Allocate 16 bytes on stack for storing xmm1 (prefix sum state)
    # Keep stack 16-byte aligned (sub $24 makes RSP 8 mod 16)
    subq    $24, %rsp

    # Zero XMM0 accumulator (current vector of partial sums)
    pxor    %xmm0, %xmm0
    # Zero XMM1 (broadcasted total sum of previous vectors)
    pxor    %xmm1, %xmm1

.Lvector_loop:
    cmpq    $4, %rdi
    jl      .Lscalar_cleanup

    # Load 4 elements from a
    vmovdqu (%rsi), %xmm2
    addq    $32, %rsi

    # Add broadcasted sum from previous vectors to all 4 lanes
    vpaddq  %xmm1, %xmm2, %xmm2

    # Inclusive scan within the vector (in xmm2)
    # After: xmm2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] + broadcast(sum)
    vpsllq  $32, %xmm2, %xmm3
    vpaddq  %xmm2, %xmm3, %xmm2
    vpsllq  $64, %xmm2, %xmm3
    vpaddq  %xmm2, %xmm3, %xmm2

    # Add running prefix sum (xmm0) to get final values for this vector
    vpaddq  %xmm0, %xmm2, %xmm2

    # Store result to out
    vmovdqu %xmm2, (%rdx)
    addq    $32, %rdx

    # Extract last element (total sum of this vector) to update xmm0 and xmm1
    vpextrq $3, %xmm2, %rax
    vpbroadcastq %rax, %xmm0          # xmm0 = [last, last, last, last]
    vpbroadcastq %rax, %xmm1          # xmm1 = same, for next iteration

    subq    $4, %rdi
    jmp     .Lvector_loop

.Lscalar_cleanup:
    # Save broadcasted sum to stack for scalar loop
    vmovq   %xmm1, (%rsp)

    # Load running prefix sum (scalar)
    vmovq   %xmm0, %rax

    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_loop:
    movq    (%rsi), %rcx
    addq    $8, %rsi
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    addq    $24, %rsp
.Lreturn:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
