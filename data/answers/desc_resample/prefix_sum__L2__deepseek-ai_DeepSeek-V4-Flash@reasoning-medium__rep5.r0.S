.text
.globl prefix_sum
prefix_sum:
    // Arguments:
    //   rdi = n (long)
    //   rsi = a (const long *)
    //   rdx = out (long *)

    // Save arguments in caller-saved registers
    movq %rdi, %r8          // r8 = n
    movq %rsi, %r9          // r9 = a
    movq %rdx, %r10         // r10 = out
    xorq %r11, %r11         // total = 0 (running sum)

    // Compute q = n/4, r = n%4
    movq %r8, %rax
    xorl %edx, %edx
    movq $4, %rcx
    divq %rcx               // rax = q, rdx = r
    movq %rax, %rcx          // rcx = q (block counter)
    testq %rcx, %rcx
    je .Lst     // if no full 4-element blocks, go to scalar remainder

.Lloop4:
    // Broadcast current total to all 4 lanes of ymm7
    vpbroadcastq %r11, %ymm7

    // Load 4 longs from a[r9]
    vmovdqu (%r9), %ymm0

    // Extract low (a[0],a[1]) and high (a[2],a[3]) 128-bit halves
    vmovdqu %xmm0, %xmm1          // xmm1 = [a0, a1]
    vextracti128 $1, %ymm0, %xmm2 // xmm2 = [a2, a3]

    // Compute prefix sum of low half: xmm3 = [a0, a0+a1]
    vpshufd $0x4e, %xmm1, %xmm4   // xmm4 = [a1, a0]
    vpaddq %xmm1, %xmm4, %xmm5    // xmm5 = [a0+a1, a0+a1]
    vblendpd $0x2, %xmm5, %xmm1, %xmm3 // low from xmm1, high from xmm5 => [a0, a0+a1]

    // Compute prefix sum of high half (without carry): xmm6 = [a2, a2+a3]
    vpshufd $0x4e, %xmm2, %xmm4   // xmm4 = [a3, a2]
    vpaddq %xmm2, %xmm4, %xmm5    // xmm5 = [a2+a3, a2+a3]
    vblendpd $0x2, %xmm5, %xmm2, %xmm6 // [a2, a2+a3]

    // Add a0+a1 to both elements of high prefix
    vpextrq $1, %xmm3, %rax       // rax = a0+a1
    vmovq %rax, %xmm8
    vpbroadcastq %xmm8, %xmm8     // xmm8 = [a0+a1, a0+a1]
    vpaddq %xmm8, %xmm6, %xmm6    // xmm6 = [a0+a1+a2, a0+a1+a2+a3]

    // Extract block sum (a0+a1+a2+a3) from high element of xmm6
    vpextrq $1, %xmm6, %rax       // rax = block_sum

    // Combine low and high halves into full 256-bit prefix result
    vinserti128 $1, %xmm6, %ymm3, %ymm0 // ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    // Add the running total to every element
    vpaddq %ymm7, %ymm0, %ymm0

    // Store result
    vmovdqu %ymm0, (%r10)

    // Update total with block sum
    addq %rax, %r11

    // Advance pointers
    addq $32, %r9
    addq $32, %r10

    // Decrement block counter
    decq %rcx
    jnz .Lloop4

.Lst:
    // Handle remainder (r = n%4) scalarly
    testq %rdx, %rdx
    je .Ldone
    movq %rdx, %rcx

.Lremloop:
    movq (%r9), %rax      // a[i]
    addq %r11, %rax       // + total
    movq %rax, (%r10)     // out[i]
    movq %rax, %r11       // total = current sum (total + a[i])
    addq $8, %r9
    addq $8, %r10
    loop .Lremloop

.Ldone:
    ret
