.section .text
.globl sort8
.type sort8, @function
sort8:
    # void sort8(long n, long *a)
    # n in %rdi, a in %rsi
    # n is positive multiple of 8

    testq   %rdi, %rdi
    jz      .Ldone

    # Number of groups = n / 8
    movq    %rdi, %rcx
    shrq    $3, %rcx            # rcx = n/8
    leaq    (%rsi, %rdi, 8), %rdx  # rdx = end pointer (a + n)
    movq    %rsi, %rax          # current pointer

.Lgroup_loop:
    # Load 8 elements (64 bytes) into YMM0
    vmovdqu (%rax), %ymm0

    # ---- Sorting network for 8 elements (Batcher odd-even merge) ----
    # Each step: vpermd to align pairs, vpmaxsq/vpminsq for min/max, vpblendd to merge.
    # vpblendd operates on dwords (32-bit). We treat qwords as two dwords.
    # Mask bit = 1 -> take from second operand (max), 0 -> first operand (min).

    # Step 1: Compare-swap (0,1) (2,3) (4,5) (6,7)  -- adjacent pairs
    vpermd  .Lmask01(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminsq %ymm0, %ymm1, %ymm1
    vpblendd $0xAA, %ymm1, %ymm2, %ymm0   # mask 10101010b: even dwords from min, odd from max

    # Step 2: Compare-swap (0,2) (1,3) (4,6) (5,7)  -- distance 2
    vpermd  .Lmask02(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminsq %ymm0, %ymm1, %ymm1
    vpblendd $0xCC, %ymm1, %ymm2, %ymm0   # mask 11001100b: dwords 0,1 from min; 2,3 from max; 4,5 min; 6,7 max

    # Step 3: Compare-swap (1,2) (5,6)  -- inner pairs of each 4-block
    vpermd  .Lmask12(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminsq %ymm0, %ymm1, %ymm1
    vpblendd $0x3030, %ymm1, %ymm2, %ymm0 # mask: dwords 4,5,12,13 from max (q1,q5), others min

    # Step 4: Compare-swap (0,4) (1,5) (2,6) (3,7)  -- distance 4 (halves)
    vpermd  .Lmask04(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminsq %ymm0, %ymm1, %ymm1
    vpblendd $0xFF00, %ymm1, %ymm2, %ymm0 # mask: low 4 qwords (dwords 0-7) from min, high 4 (8-15) from max

    # Step 5: Compare-swap (2,4) (3,5)  -- cross middle
    vpermd  .Lmask24(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminsq %ymm0, %ymm1, %ymm1
    vpblendd $0x0F00, %ymm1, %ymm2, %ymm0 # mask: dwords 8-11 (q4,q5) from max, 4-7 (q2,q3) from min

    # Step 6: Compare-swap (1,2) (3,4) (5,6)  -- final adjacent
    vpermd  .Lmask12_34_56(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminsq %ymm0, %ymm1, %ymm1
    vpblendd $0x3330, %ymm1, %ymm2, %ymm0 # mask: dwords 4,5,8,9,12,13 from max (q1,q3,q5), others min

    # Store sorted 8 elements
    vmovdqu %ymm0, (%rax)

    addq    $32, %rax
    cmpq    %rdx, %rax
    jne     .Lgroup_loop

.Ldone:
    vzeroupper
    ret

.section .rodata
.align 32
# vpermd masks: 16 bytes per 128-bit lane, 32 bytes total for YMM.
# Each byte = source dword index (0-15) for destination dword.
# Qword i occupies dwords 2i and 2i+1.

# Swap q0<->q1, q2<->q3, q4<->q5, q6<->q7
# Dwords: 0,1<->2,3 | 4,5<->6,7 | 8,9<->10,11 | 12,13<->14,15
.Lmask01:
.byte 2,3,0,1, 6,7,4,5, 10,11,8,9, 14,15,12,13
.byte 2,3,0,1, 6,7,4,5, 10,11,8,9, 14,15,12,13

# Swap q0<->q2, q1<->q3, q4<->q6, q5<->q7 (distance 2)
# Dwords 0,1<->4,5 | 2,3<->6,7 | 8,9<->12,13 | 10,11<->14,15
.Lmask02:
.byte 4,5,6,7, 0,1,2,3, 12,13,14,15, 8,9,10,11
.byte 4,5,6,7, 0,1,2,3, 12,13,14,15, 8,9,10,11

# Swap q1<->q2, q5<->q6 (keep q0,q3,q4,q7)
# Dwords: 0,1 | 4,5,2,3 | 6,7 | 8,9 | 12,13,10,11 | 14,15
.Lmask12:
.byte 0,1, 4,5,2,3, 6,7, 8,9, 12,13,10,11, 14,15
.byte 0,1, 4,5,2,3, 6,7, 8,9, 12,13,10,11, 14,15

# Swap low 128 <-> high 128 (q0..q3 <-> q4..q7)
# Dwords 0-7 <-> 8-15
.Lmask04:
.byte 8,9,10,11,12,13,14,15, 0,1,2,3,4,5,6,7
.byte 8,9,10,11,12,13,14,15, 0,1,2,3,4,5,6,7

# Swap q2<->q4, q3<->q5 (keep q0,q1,q6,q7)
# Dwords: 0,1, 2,3, 8,9,10,11, 4,5,6,7, 12,13, 14,15
.Lmask24:
.byte 0,1, 2,3, 8,9,10,11, 4,5,6,7, 12,13, 14,15
.byte 0,1, 2,3, 8,9,10,11, 4,5,6,7, 12,13, 14,15

# Swap q1<->q2, q3<->q4, q5<->q6 (keep q0,q7)
# Dwords: 0,1, 4,5,2,3, 8,9,6,7, 12,13,10,11, 14,15
.Lmask12_34_56:
.byte 0,1, 4,5,2,3, 8,9,6,7, 12,13,10,11, 14,15
.byte 0,1, 4,5,2,3, 8,9,6,7, 12,13,10,11, 14,15

.section .text
.size sort8, .-sort8
