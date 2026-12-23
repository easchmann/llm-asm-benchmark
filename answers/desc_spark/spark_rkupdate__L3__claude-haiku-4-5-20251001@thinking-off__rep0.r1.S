.global spark_rkupdate
.text
spark_rkupdate:
sub $256, %rsp

# Load arguments from stack (c1, c2, c3, smalldens, smalle)
movsd 264(%rsp), %xmm7
movsd 272(%rsp), %xmm6
movsd 280(%rsp), %xmm5
movsd 288(%rsp), %xmm4
movsd 296(%rsp), %xmm3

# Precompute c3*dt/dx
movq %r8, %xmm8
cvtsi2sd %r8d, %xmm8
movq %r9, %xmm9
cvtsi2sd %r9d, %xmm9
movsd %xmm5, %xmm10
divsd %xmm9, %xmm10
mulsd %xmm5, %xmm10

# Actually, let me recalculate - dt is in r8, dx is in r9
movsd (%rsp), %xmm8          # temporary space - we'll use proper conversion
# Better approach: use memory for dt/dx calculation
movq %r8, 80(%rsp)
movq %r9, 88(%rsp)
movsd 80(%rsp), %xmm8
movsd 88(%rsp), %xmm9
divsd %xmm9, %xmm8
mulsd %xmm5, %xmm8

# Store 0.5 in memory for later use
movsd $0.5, %xmm11
movsd %xmm11, 96(%rsp)

xor %r15, %r15

.Lloop:
cmp %r15, %rdi
jge .Lexit

mov %r15, %r10
imul $6, %r10
mov %r15, %r11
imul $5, %r11
mov %r11, %r12
add $5, %r12

# Load s0 and compute conserved variables
movsd 0(%rsi,%r10,8), %xmm0
movsd 8(%rsi,%r10,8), %xmm1
movsd 16(%rsi,%r10,8), %xmm2
movsd 24(%rsi,%r10,8), %xmm9
movsd 32(%rsi,%r10,8), %xmm11

movsd %xmm0, %xmm12
movsd %xmm0, %xmm13
mulsd %xmm1, %xmm13
movsd %xmm0, %xmm14
mulsd %xmm2, %xmm14
movsd %xmm0, %xmm15
mulsd %xmm9, %xmm15
movsd %xmm0, %xmm0
mulsd %xmm11, %xmm0

movsd %xmm12, 0(%rsp)
movsd %xmm13, 8(%rsp)
movsd %xmm14, 16(%rsp)
movsd %xmm15, 24(%rsp)
movsd %xmm0, 32(%rsp)

# Load s and compute conserved variables
movsd 0(%rdx,%r10,8), %xmm0
movsd 8(%rdx,%r10,8), %xmm1
movsd 16(%rdx,%r10,8), %xmm2
movsd 24(%rdx,%r10,8), %xmm9
movsd 32(%rdx,%r10,8), %xmm11

movsd %xmm0, %xmm12
movsd %xmm0, %xmm13
mulsd %xmm1, %xmm13
movsd %xmm0, %xmm14
mulsd %xmm2, %xmm14
movsd %xmm0, %xmm15
mulsd %xmm9, %xmm15
movsd %xmm0, %xmm0
mulsd %xmm11, %xmm0

movsd %xmm12, 40(%rsp)
movsd %xmm13, 48(%rsp)
movsd %xmm14, 56(%rsp)
movsd %xmm15, 64(%rsp)
movsd %xmm0, 72(%rsp)

# Load and process fluxes
movsd 0(%rcx,%r11,8), %xmm0
movsd 0(%rcx,%r12,8), %xmm1
subsd %xmm0, %xmm1
mulsd %xmm8, %xmm1

movsd 8(%rcx,%r11,8), %xmm0
movsd 8(%rcx,%r12,8), %xmm2
subsd %xmm0, %xmm2
mulsd %xmm8, %xmm2

movsd 16(%rcx,%r11,8), %xmm0
movsd 16(%rcx,%r12,8), %xmm9
subsd %xmm0, %xmm9
mulsd %xmm8, %xmm9

movsd 24(%rcx,%r11,8), %xmm0
movsd 24(%rcx,%r12,8), %xmm10
subsd %xmm0, %xmm10
mulsd %xmm8, %xmm10

movsd 32(%rcx,%r11,8), %xmm0
movsd 32(%rcx,%r12,8), %xmm11
subsd %xmm0, %xmm11
mulsd %xmm8, %xmm11

# Combine: c1*s0 + c2*s - flux
movsd 0(%rsp), %xmm0
movsd 40(%rsp), %xmm12
mulsd %xmm7, %xmm0
mulsd %xmm6, %xmm12
addsd %xmm12, %xmm0
subsd %xmm1, %xmm0
maxsd %xmm4, %xmm0

movsd 8(%rsp), %xmm12
movsd 48(%rsp), %xmm13
mulsd %xmm7, %xmm12
mulsd %xmm6, %xmm13
addsd %xmm13, %xmm12
subsd %xmm2, %xmm12

movsd 16(%rsp), %xmm13
movsd 56(%rsp), %xmm14
mulsd %xmm7, %xmm13
mulsd %xmm6, %xmm14
addsd %xmm14, %xmm13
subsd %xmm9, %xmm13

movsd 24(%rsp), %xmm14
movsd 64(%rsp), %xmm15
mulsd %xmm7, %xmm14
mulsd %xmm6, %xmm15
addsd %xmm15, %xmm14
subsd %xmm10, %xmm14

movsd 32(%rsp), %xmm15
movsd 72(%rsp), %xmm1
mulsd %xmm7, %xmm15
mulsd %xmm6, %xmm1
addsd %xmm1, %xmm15
subsd %xmm11, %xmm15

# Divide by density for velocities and energy
movsd %xmm12, %xmm1
divsd %xmm0, %xmm1

movsd %xmm13, %xmm2
divsd %xmm0, %xmm2

movsd %xmm14, %xmm9
divsd %xmm0, %xmm9

movsd %xmm15, %xmm10
divsd %xmm0, %xmm10
maxsd %xmm3, %xmm10

# Internal energy
movsd %xmm1, %xmm11
mulsd %xmm11, %xmm11
movsd %xmm2, %xmm12
mulsd %xmm12, %xmm12
addsd %xmm12, %xmm11
movsd %xmm9, %xmm12
mulsd %xmm12, %xmm12
addsd %xmm12, %xmm11
movsd 96(%rsp), %xmm12
mulsd %xmm12, %xmm11
movsd %xmm10, %xmm12
subsd %xmm11, %xmm12
maxsd %xmm3, %xmm12

# Store results
movsd %xmm0, 0(%rdx,%r10,8)
movsd %xmm1, 8(%rdx,%r10,8)
movsd %xmm2, 16(%rdx,%r10,8)
movsd %xmm9, 24(%rdx,%r10,8)
movsd %xmm10, 32(%rdx,%r10,8)
movsd %xmm12, 40(%rdx,%r10,8)

inc %r15
jmp .Lloop

.Lexit:
add $256, %rsp
ret
