.text
.globl sort8
.type sort8,@function

sort8:
    # rdi = n (multiple of 8), rsi = pointer to array
    xor %rcx,%rcx               # index = 0
    
.Lloop:
    cmp %rdi,%rcx
    jge .Ldone
    
    # Load 8 elements into ymm0: [a0,a1,a2,a3,a4,a5,a6,a7]
    vmovdqu (%rsi,%rcx,8),%ymm0
    
    # ===== Sorting network for 8 elements =====
    
    # Step 1: Sort adjacent pairs (0,1), (2,3), (4,5), (6,7)
    # Pattern: [1,0,3,2,5,4,7,6]
    vpermq $0x9c,%ymm0,%ymm1
    vpcmpgtq %ymm0,%ymm1,%ymm2   # compare a[i] > a[j] for swapped positions
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3  # min in ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0  # max in ymm0
    # Now ymm0 has each adjacent pair sorted (smaller first)
    
    # Step 2: Sort (0,2), (1,3), (4,6), (5,7)
    # Pattern: [2,3,0,1,6,7,4,5]
    vpermq $0xa5,%ymm0,%ymm1
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    # Now first 4 elements are sorted, last 4 elements are sorted
    
    # Step 3: Cross middle: (2,4) and (3,5)
    # Pattern: [0,1,4,5,2,3,6,7]  (swap positions 2,3 with 4,5)
    vpermq $0x1e,%ymm0,%ymm1     # 0x1e = 01 11 10 00 -> [0,1,4,5,2,3,6,7]
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    # Now a[2] <= a[4] and a[3] <= a[5]
    
    # Step 4: Wider crosses: (0,4), (1,5), (2,6), (3,7)
    # Pattern: swap halves: [4,5,6,7,0,1,2,3]
    vpermq $0x4e,%ymm0,%ymm1
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    # Now a[i] <= a[i+4] for i=0..3
    
    # Step 5: Adjacent fixes: (1,2), (3,4), (5,6)
    # Pattern: swap adjacent pairs starting at position 1: 
    # [0,2,1,4,3,6,5,7]
    vpermq $0x63,%ymm0,%ymm1     # 0x63 = 01 10 00 11 -> [0,2,1,4,3,6,5,7]
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    
    # Step 6: Final adjacent pairs: (0,1), (2,3), (4,5), (6,7)
    vpermq $0x9c,%ymm0,%ymm1
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    
    # Store result
    vmovdqu %ymm0,(%rsi,%rcx,8)
    
    add $8,%rcx
    jmp .Lloop
    
.Ldone:
    ret

.size sort8, .-sort8
