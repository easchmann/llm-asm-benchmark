.global spark_rkupdate
.text
spark_rkupdate:
push %r15
sub $64, %rsp

# Save arguments that we'll reuse
movsd %xmm0, 0(%rsp)    # dt
movsd %xmm1, 8(%rsp)    # dx
movsd %xmm2, 16(%rsp)   # c1
movsd %xmm3, 24(%rsp)   # c2
movsd %xmm4, 32(%rsp)   # c3
movsd %xmm5, 40(%rsp)   # smalldens
movsd %xmm6, 48(%rsp)   # smalle

# Precompute c3*dt/dx
movsd 0(%rsp), %xmm7
movsd 8(%rsp), %xmm8
divsd %xmm8, %xmm7
movsd 32(%rsp), %xmm8
mulsd %xmm7, %xmm8
movsd %xmm8, 56(%rsp)

xor %r15, %r15

.Lloop:
cmp %rdi, %r15
jge .Lexit

mov %r15, %r10
imul $6, %r10
mov %r15, %r11
imul $5, %r11

# Load s0
movsd 0(%rsi,%r10,8), %xmm0
movsd 8(%rsi,%r10,8), %xmm1
movsd 16(%rsi,%r10,8), %xmm2
movsd 24(%rsi,%r10,8), %xmm3
movsd 32(%rsi,%r10,8), %xmm4

# Convert s0 to conserved
movsd %xmm0, %xmm10
mulsd %xmm10, %xmm1
mulsd %xmm10, %xmm2
mulsd %xmm10, %xmm3
mulsd %xmm10, %xmm4

movsd %xmm10, %xmm7
movsd %xmm1, %xmm8
movsd %xmm2, %xmm11
movsd %xmm3, %xmm12
movsd %xmm4, %xmm13

# Load s
movsd 0(%rdx,%r10,8), %xmm0
movsd 8(%rdx,%r10,8), %xmm1
movsd 16(%rdx,%r10,8), %xmm2
movsd 24(%rdx,%r10,8), %xmm3
movsd 32(%rdx,%r10,8), %xmm4

# Convert s to conserved
movsd %xmm0, %xmm14
mulsd %xmm14, %xmm1
mulsd %xmm14, %xmm2
mulsd %xmm14, %xmm3
mulsd %xmm14, %xmm4

# Load fluxes
mov %r11, %r12
add $5, %r12

movsd 0(%rcx,%r11,8), %xmm5
movsd 0(%rcx,%r12,8), %xmm6
subsd %xmm5, %xmm6

movsd 8(%rcx,%r11,8), %xmm5
movsd 8(%rcx,%r12,8), %xmm9
subsd %xmm5, %xmm9

movsd 16(%rcx,%r11,8), %xmm5
movsd 16(%rcx,%r12,8), %xmm15
subsd %xmm5, %xmm15

# Note: need more temp storage
movsd 24(%rcx,%r11,8), %xmm5
movsd 24(%rcx,%r12,8), %xmm0
subsd %xmm5, %xmm0

movsd 32(%rcx,%r11,8), %xmm5
movsd 32(%rcx,%r12,8), %xmm10
subsd %xmm5, %xmm10

# Multiply flux diffs by c3*dt/dx
movsd 56(%rsp), %xmm5
mulsd %xmm5, %xmm6
mulsd %xmm5, %xmm9
mulsd %xmm5, %xmm15
mulsd %xmm5, %xmm0
mulsd %xmm5, %xmm10

# Combine: c1*s0_cons + c2*s_cons - flux_diff
movsd 16(%rsp), %xmm5
movsd 24(%rsp), %xmm11
mulsd %xmm5, %xmm7
mulsd %xmm11, %xmm14
addsd %xmm14, %xmm7
subsd %xmm6, %xmm7
movsd 40(%rsp), %xmm5
maxsd %xmm5, %xmm7

# px
movsd 16(%rsp), %xmm5
movsd 24(%rsp), %xmm12
mulsd %xmm5, %xmm8
mulsd %xmm12, %xmm1
addsd %xmm1, %xmm8
subsd %xmm9, %xmm8

# py
movsd 16(%rsp), %xmm5
movsd 24(%rsp), %xmm14
mulsd %xmm5, %xmm11
mulsd %xmm14, %xmm2
addsd %xmm2, %xmm11
subsd %xmm15, %xmm11

# pz
movsd 16(%rsp), %xmm5
movsd 24(%rsp), %xmm14
mulsd %xmm5, %xmm12
mulsd %xmm14, %xmm3
addsd %xmm3, %xmm12
subsd %xmm0, %xmm12

# energy
movsd 16(%rsp), %xmm5
movsd 24(%rsp), %xmm14
mulsd %xmm5, %xmm13
mulsd %xmm14, %xmm4
addsd %xmm4, %xmm13
subsd %xmm10, %xmm13

# Divide by density
movsd %xmm8, %xmm1
divsd %xmm7, %xmm1

movsd %xmm11, %xmm2
divsd %xmm7, %xmm2

movsd %xmm12, %xmm3
divsd %xmm7, %xmm3

movsd %xmm13, %xmm4
divsd %xmm7, %xmm4
movsd 48(%rsp), %xmm5
maxsd %xmm5, %xmm4

# Internal energy
movsd .Lhalf(%rip), %xmm5
movsd %xmm1, %xmm6
mulsd %xmm6, %xmm6
movsd %xmm2, %xmm0
mulsd %xmm0, %xmm0
addsd %xmm0, %xmm6
movsd %xmm3, %xmm0
mulsd %xmm0, %xmm0
addsd %xmm0, %xmm6
mulsd %xmm5, %xmm6
movsd %xmm4, %xmm0
subsd %xmm6, %xmm0
movsd 48(%rsp), %xmm5
maxsd %xmm5, %xmm0

# Store
movsd %xmm7, 0(%rdx,%r10,8)
movsd %xmm1, 8(%rdx,%r10,8)
movsd %xmm2, 16(%rdx,%r10,8)
movsd %xmm3, 24(%rdx,%r10,8)
movsd %xmm4, 32(%rdx,%r10,8)
movsd %xmm0, 40(%rdx,%r10,8)

inc %r15
jmp .Lloop

.Lexit:
add $64, %rsp
pop %r15
ret

.data
.Lhalf: .double 0.5
