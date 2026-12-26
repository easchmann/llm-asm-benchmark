	.text
	.globl sort8
	.p2align 4, 0x90
sort8:
	# Arguments:
	#   rdi: long n
	#   rsi: long *a
	#
	# This function sorts 64-bit integers 8 at a time using a 19-comparator 
	# sorting network. We use the AVX2 instruction set.
	
	testq	%rdi, %rdi
	jle	.Ldone

	# Compute the end pointer: rdi = a + n * 8
	leaq	(%rsi, %rdi, 8), %rdi

	.p2align 4
.Lloop:
	# Load 8 longs (v[0]..v[7]) into ymm0
	vmovdqu	(%rsi), %ymm0
	# Permute elements to set up v[2], v[6] in the lower word of each 256-bit lane (128-bit segments)
	# Standard layout assumed for vpmovsxbq: [a7 a6 a5 a4 a3 a2 a1 a0]
	# Permutation: [a7 a5 a6 a4 a3 a1 a2 a0]
	vpermq	$0xD8, %ymm0, %ymm6
	# 1. {0, 1} -> v0 vs v1
	vpcmpgtq %ymm6, %ymm0, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm6, %ymm2  # swap 0 and 2
	vblendvpd %ymm1, %ymm6, %ymm0, %ymm0
	# 2. {2, 3} -> v2 vs v3
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm3  # swap 2 and 3
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm2
	# 3. {4, 5} -> v4 vs v5
	vpcmpgtq %ymm3, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm3, %ymm0  # swap 4 and 5
	vblendvpd %ymm1, %ymm3, %ymm2, %ymm2
	# 4. {6, 7} -> v6 vs v7
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm3  # swap 6 and 7
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm0
	
	# 5. {0, 2} -> v0 vs v2
	vpcmpgtq %ymm3, %ymm0, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm3, %ymm2  # swap 0 and 2
	vblendvpd %ymm1, %ymm3, %ymm0, %ymm0
	# 6. {1, 3} -> v1 vs v3
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm3  # swap 1 and 3
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm2
	# 7. {4, 6} -> v4 vs v6
	vpcmpgtq %ymm3, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm3, %ymm0  # swap 4 and 6
	vblendvpd %ymm1, %ymm3, %ymm2, %ymm2
	# 8. {5, 7} -> v5 vs v7
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm3  # swap 5 and 7
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm0

	# 9. {1, 2} -> v1 vs v2
	vpcmpgtq %ymm3, %ymm0, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm3, %ymm2  # swap 1 and 2
	vblendvpd %ymm1, %ymm3, %ymm0, %ymm0
	# 10. {5, 6} -> v5 vs v6
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm3  # swap 5 and 6
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm2
	# 11. {0, 4} -> v0 vs v4
	vpcmpgtq %ymm3, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm3, %ymm0  # swap 0 and 4
	vblendvpd %ymm1, %ymm3, %ymm2, %ymm2
	# 12. {3, 7} -> v3 vs v7
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm3  # swap 3 and 7
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm0

	# 13. {1, 5} -> v1 vs v5
	vpcmpgtq %ymm3, %ymm0, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm3, %ymm2  # swap 1 and 5
	vblendvpd %ymm1, %ymm3, %ymm0, %ymm0
	# 14. {2, 6} -> v2 vs v6
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm3  # swap 2 and 6
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm2
	# 15. {1, 4} -> v1 vs v4
	vpcmpgtq %ymm3, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm3, %ymm0  # swap 1 and 4
	vblendvpd %ymm1, %ymm3, %ymm2, %ymm2
	# 16. {3, 6} -> v3 vs v6
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm3  # swap 3 and 6
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm0

	# 17. {2, 4} -> v2 vs v4
	vpcmpgtq %ymm3, %ymm0, %ymm1
	vblendvpd %ymm1, %ymm0, %ymm3, %ymm2  # swap 2 and 4
	vblendvpd %ymm1, %ymm3, %ymm0, %ymm0
	# 18. {3, 5} -> v3 vs v5
	vpcmpgtq %ymm0, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm0, %ymm3  # swap 3 and 5
	vblendvpd %ymm1, %ymm0, %ymm2, %ymm2
	# 19. {3, 4} -> v3 vs v4
	vpcmpgtq %ymm3, %ymm2, %ymm1
	vblendvpd %ymm1, %ymm2, %ymm3, %ymm0  # swap 3 and 4
	
	vmovdqu	%ymm0, (%rsi)
	addq	$8, %rsi
	# check if done
	cmpq	%rsi, %rdi
	jg	.Lloop

.Ldone:
	ret
