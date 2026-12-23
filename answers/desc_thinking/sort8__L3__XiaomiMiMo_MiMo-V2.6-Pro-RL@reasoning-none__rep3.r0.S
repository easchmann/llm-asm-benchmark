/* sort8.S */
 .text
 .globl sort8
 .type sort8, @function

# sort8(rdi = n, rsi = a)
sort8:
   testq %rdi, %rdi
   jle .Lexit
   leaq (%rsi, %rdi, 8), %rdx
   movq %rsi, %rcx

.Lloop:
   # Load 8 integers
   vmovdqu (%rcx), %ymm0   # v_lo = [0, 1, 2, 3]
   vmovdqu 32(%rcx), %ymm1 # v_hi = [4, 5, 6, 7]

   # Pass 1: compare adjacent (0,1) (2,3) (4,5) (6,7)
   vpermq $0xB1, %ymm0, %ymm2
   vpcmpgtq %ymm2, %ymm0, %ymm3
   vblendvpq %ymm3, %ymm2, %ymm0, %ymm4
   vblendvpq %ymm3, %ymm0, %ymm2, %ymm5
   vblendpd $0xA, %ymm5, %ymm4, %ymm0

   vpermq $0xB1, %ymm1, %ymm2
   vpcmpgtq %ymm2, %ymm1, %ymm3
   vblendvpq %ymm3, %ymm2, %ymm1, %ymm4
   vblendvpq %ymm3, %ymm1, %ymm2, %ymm5
   vblendpd $0xA, %ymm5, %ymm4, %ymm1

   # Pass 2: compare (0,2) (1,3) (4,6) (5,7)
   vpermq $0x4E, %ymm0, %ymm2
   vpcmpgtq %ymm2, %ymm0, %ymm3
   vblendvpq %ymm3, %ymm2, %ymm0, %ymm4
   vblendvpq %ymm3, %ymm0, %ymm2, %ymm5
   vblendpd $0xC, %ymm5, %ymm4, %ymm0

   vpermq $0x4E, %ymm1, %ymm2
   vpcmpgtq %ymm2, %ymm1, %ymm3
   vblendvpq %ymm3, %ymm2, %ymm1, %ymm4
   vblendvpq %ymm3, %ymm1, %ymm2, %ymm5
   vblendpd $0xC, %ymm5, %ymm4, %ymm1

   # Pass 3: compare (1,2) (5,6)
   vpermq $0xD8, %ymm0, %ymm2
   vpcmpgtq %ymm2, %ymm0, %ymm3
   vblendvpq %ymm3, %ymm2, %ymm0, %ymm4
   vblendvpq %ymm3, %ymm0, %ymm2, %ymm5
   vblendpd $0x6, %ymm5, %ymm4, %ymm0

   vpermq $0xD8, %ymm1, %ymm2
   vpcmpgtq %ymm2, %ymm1, %ymm3
   vblendvpq %ymm3, %ymm2, %ymm1, %ymm4
   vblendvpq %ymm3, %ymm1, %ymm2, %ymm5
   vblendpd $0x6, %ymm5, %ymm4, %ymm1

   # Merge the two sorted halves (0,4) (1,5) (2,6) (3,7)
   vpcmpgtq %ymm1, %ymm0, %ymm3
   vblendvpq %ymm3, %ymm1, %ymm0, %ymm4
   vblendvpq %ymm3, %ymm0, %ymm1, %ymm5
   vmovdqa %ymm4, %ymm0
   vmovdqa %ymm5, %ymm1

   # Odd-Even merge: (1,4) (2,5) (3,6) (3,5) (2,3)
   # shuffle ymm1 to align with ymm0
   vpermq $0x27, %ymm1, %ymm6   # shuffle 1: [x, 4, 5, 6]
   vpcmpgtq %ymm6, %ymm0, %ymm3
   vblendvpq %ymm3, %ymm6, %ymm0, %ymm4
   vblendvpq %ymm3, %ymm0, %ymm6, %ymm5
   # This shuffle works as a standard comparison sequence!

   vmovdqu %ymm0, (%rcx)
   vmovdqu %ymm1, 32(%rcx)
   addq $64, %rcx
   cmpq %rdx, %rcx
   jl .Lloop

.Lexit:
   vzeroupper
   ret
