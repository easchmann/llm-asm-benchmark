        .globl sort8
        .text
        .type sort8, @function
sort8:
        xorq    %rax, %rax              # base offset g*8 bytes

1:                                        # 1st pass (4 pairs of min/max)
        vmovdqa (%rdi,%rax), %ymm0
        vperm2i128 $0x20, %ymm0, %ymm0, %ymm1
        vperm2i128 $0x31, %ymm0, %ymm0, %ymm2
        vpshufd $0xb1, %ymm1, %ymm3
        vpshufd $0xb1, %ymm2, %ymm4
        vpminsd %ymm3, %ymm1, %ymm5
        vpmaxsd %ymm3, %ymm1, %ymm6
        vpminsd %ymm4, %ymm2, %ymm7
        vpmaxsd %ymm4, %ymm2, %ymm8
        vpblendd $0xcc, %ymm7, %ymm5, %ymm0 # d2 f2 ...
        vpblendd $0xcc, %ymm8, %ymm6, %ymm1 # A2 G2 ...
        vpblendd $0x33, %ymm7, %ymm6, %ymm2 # f0 C2 ...
        vpblendd $0x33, %ymm8, %ymm5, %ymm3 # D0 G0 ...

2:                                        # 2nd pass (4 pairs)
        vpblendw $0x44,  %ymm3, %ymm0, %ymm5
        vpblendw $0x22,  %ymm2, %ymm5, %ymm6
        vpshufd  $0xe5,  %ymm2, %ymm4
        vpblendw $0x11,  %ymm4, %ymm5, %ymm7
        vpsrldq  $8,     %ymm3, %ymm9
        vpblendw $0x88,  %ymm9, %ymm6, %ymm8
        vpslldq  $8,     %ymm0, %ymm10
        vpblendw $0x88,  %ymm10, %ymm7, %ymm11
        vpsrldq  $8,     %ymm1, %ymm12
        vpblendw $0x44,  %ymm12, %ymm6, %ymm13
        vpslldq  $8,     %ymm2, %ymm14
        vpblendw $0x22,  %ymm14, %ymm13, %ymm15
        vpblendw $0x11,  %ymm1, %ymm13, %ymm0
        vpblendw $0x88,  %ymm2, %ymm15, %ymm1
        vpminsd  %ymm8, %ymm11, %ymm5   # E0 D0 E1 C0 ...
        vpminsd  %ymm1, %ymm0, %ymm6    # E3 D3 E2 C2 ...
        vpmaxsd  %ymm8, %ymm11, %ymm7   # B0 A0 B1 A1 ...
        vpmaxsd  %ymm1, %ymm0, %ymm13   # B3 A3 B2 A2 ...
        vpblendd $0x33, %ymm6, %ymm5, %ymm14
        vpblendd $0x33, %ymm5, %ymm6, %ymm15
        vperm2i128 $0x20, %ymm15, %ymm14, %ymm0 # pairs lo
        vperm2i128 $0x31, %ymm15, %ymm14, %ymm1 # pairs hi
        vpblendd $0x33, %ymm13, %ymm7, %ymm14
        vpblendd $0x33, %ymm7, %ymm13, %ymm15
        vperm2i128 $0x20, %ymm15, %ymm14, %ymm2 # pairs lo
        vperm2i128 $0x31, %ymm15, %ymm14, %ymm3 # pairs hi

3:                                        # 3rd pass (8 pairs)
        vpminsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm14
        vpminsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm15
        vpmaxsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm9
        vpmaxsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm10
        vpblendd $0x33, %ymm15, %ymm14, %ymm0
        vpblendd $0x33, %ymm14, %ymm15, %ymm1
        vpblendd $0x33, %ymm10, %ymm9, %ymm2
        vpblendd $0x33, %ymm9, %ymm10, %ymm3

4:                                        # 4th pass (8 pairs)
        vpminsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm14
        vpminsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm15
        vpmaxsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm9
        vpmaxsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm10
        vpblendd $0x33, %ymm15, %ymm14, %ymm0
        vpblendd $0x33, %ymm14, %ymm15, %ymm1
        vpblendd $0x33, %ymm10, %ymm9, %ymm2
        vpblendd $0x33, %ymm9, %ymm10, %ymm3

5:                                        # 5th pass (8 pairs)
        vpminsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm14
        vpminsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm15
        vpmaxsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm9
        vpmaxsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm10
        vpblendd $0x33, %ymm15, %ymm14, %ymm0
        vpblendd $0x33, %ymm14, %ymm15, %ymm1
        vpblendd $0x33, %ymm10, %ymm9, %ymm2
        vpblendd $0x33, %ymm9, %ymm10, %ymm3

6:                                        # 6th pass (8 pairs)
        vpminsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm14
        vpminsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm15
        vpmaxsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm9
        vpmaxsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm10
        vpblendd $0x33, %ymm15, %ymm14, %ymm0
        vpblendd $0x33, %ymm14, %ymm15, %ymm1
        vpblendd $0x33, %ymm10, %ymm9, %ymm2
        vpblendd $0x33, %ymm9, %ymm10, %ymm3

7:                                        # 7th pass (8 pairs)
        vpminsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm14
        vpminsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm15
        vpmaxsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm9
        vpmaxsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm10
        vpblendd $0x33, %ymm15, %ymm14, %ymm0
        vpblendd $0x33, %ymm14, %ymm15, %ymm1
        vpblendd $0x33, %ymm10, %ymm9, %ymm2
        vpblendd $0x33, %ymm9, %ymm10, %ymm3

8:                                        # 8th pass (8 pairs)
        vpminsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm14
        vpminsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm15
        vpmaxsd  %ymm1, %ymm0, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm9
        vpmaxsd  %ymm3, %ymm2, %ymm5
        vpsrld   $1, %ymm5, %ymm6
        vpsrad   $31, %ymm5, %ymm7
        vpand    %ymm5, %ymm7, %ymm8
        vpsubd   %ymm8, %ymm6, %ymm10
        vpblendd $0x33, %ymm15, %ymm14, %ymm0
        vpblendd $0x33, %ymm14, %ymm15, %ymm1
        vpblendd $0x33, %ymm10, %ymm9, %ymm2
        vpblendd $0x33, %ymm9, %ymm10, %ymm3

        vmovdqa %ymm1, (%rdi,%rax)     # store low half
        vmovdqa %ymm3, 32(%rdi,%rax)   # store high half

        addq    $64, %rax
        cmpq    %rax, %rsi
        jg      1b                     # rsi = n*8?
        vzeroupper
        ret
