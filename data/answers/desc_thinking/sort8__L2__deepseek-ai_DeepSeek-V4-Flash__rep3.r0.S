.text
.globl sort8
.type sort8,@function
sort8:
    xor %ecx,%ecx
.Lloop:
    cmp %rdi,%rcx
    jge .Ldone
    vmovdqu (%rsi,%rcx,8),%ymm0
    # Define all 19 compare-exchanges (values in comments)
    # 1 (0,1)
    vpermq $0x4e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 2 (2,3)
    vpermq $0xb1,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 3 (4,5)
    vpermq $0x4e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 4 (6,7)
    vpermq $0xb1,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 5 (0,2)
    vpermq $0x31,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 6 (1,3)
    vpermq $0x8e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 7 (4,6)
    vpermq $0x31,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 8 (5,7)
    vpermq $0x8e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 9 (0,4)
    vpermq $0x0e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 10 (1,5)
    vpermq $0x2e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 11 (2,6)
    vpermq $0x4e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 12 (3,7)
    vpermq $0x6e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 13 (2,4)
    vpermq $0x39,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 14 (3,5)
    vpermq $0x9c,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 15 (1,4)
    vpermq $0x1e,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 16 (3,6)
    vpermq $0x4b,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 17 (1,2)
    vpermq $0xb4,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 18 (3,4)
    vpermq $0xc6,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0
    # 19 (5,6)
    vpermq $0x8d,%ymm0,%ymm1
    vpminsq %ymm1,%ymm0,%ymm2
    vpmaxsq %ymm1,%ymm0,%ymm3
    vpblendd $0xcc,%ymm2,%ymm3,%ymm0

    vmovdqu %ymm0,(%rsi,%rcx,8)
    add $8,%rcx
    jmp .Lloop
.Ldone:
    vzeroupper
    ret
.size sort8,.-sort8
